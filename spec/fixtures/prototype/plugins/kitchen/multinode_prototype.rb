# frozen_string_literal: true

require "kitchen"
require "kitchen/multinode"

module Kitchen
  # Stage 2 prototype glue. It answers one question: can multi-node instances run on
  # unmodified Test Kitchen 4.3.0? It is test-only code; the real Core API is built in
  # stages 3-4 from the findings recorded in docs/reports/stage-2.md.
  module MultinodePrototype
    STATE_KEY = :multinode
    LEGACY_NODE = "default"

    # Maps a typed endpoint from inventory to the state keys a standard transport reads.
    ENDPOINT_ADAPTERS = {
      local_dir: ->(endpoint) { { mn_root: endpoint.fetch(:path) } },
    }.freeze

    module_function

    def native?(plugin)
      plugin.respond_to?(:multinode_api_version)
    end

    # Runs before any resource exists.
    def preflight!(driver, topology)
      version = driver.multinode_api_version
      unless Multinode::API.supported?(version)
        raise Multinode::IncompatibleAPIError,
          "#{driver.name} implements multinode API #{version.inspect}; " \
          "Core supports #{Multinode::API::SUPPORTED_VERSIONS.inspect}"
      end
      normalize_topology(topology)
    end

    def normalize_topology(topology)
      nodes = (topology || {})[:nodes]
      unless nodes.is_a?(Hash) && !nodes.empty?
        raise Multinode::TopologyError, "topology.nodes must be a non-empty mapping"
      end

      nodes.each_with_object({}) do |(name, spec), result|
        name = name.to_s
        unless name.match?(/\A[a-z0-9]([a-z0-9-]*[a-z0-9])?\z/)
          raise Multinode::TopologyError, "invalid node name #{name.inspect}"
        end

        result[name] = spec || {}
      end
    end

    def nodes(state)
      (state.dig(STATE_KEY, :nodes) || {}).transform_keys(&:to_s)
    end

    # Yields { node_name => connection } and always closes connections and per-node
    # transports, including when the block raises.
    def with_connections(instance, state)
      transports = {}
      connections = {}
      if native?(instance.driver)
        nodes(state).each do |node, data|
          transport = node_transport(instance)
          transports[node] = transport
          connections[node] = transport.connection(state.merge(endpoint_state(data)))
        end
      else
        connections[LEGACY_NODE] = instance.transport.connection(state)
      end
      yield connections
    ensure
      connections.each_value(&:close)
      transports.each_value(&:cleanup!)
      instance.transport.cleanup! unless native?(instance.driver)
    end

    # One transport object per node: the SSH transport caches a single connection and
    # closes it whenever the connection options change.
    def node_transport(instance)
      template = instance.transport
      # Finding: Kitchen exposes no public accessor for a plugin's original config.
      # Kitchen writes defaults into the hash it receives, so pass a copy.
      config = template.instance_variable_get(:@provided_config).dup
      template.class.new(config).finalize_config!(instance)
    end

    def endpoint_state(data)
      access = data.fetch(:access)
      type, endpoint = access.first
      adapter = ENDPOINT_ADAPTERS.fetch(type.to_sym) do
        raise Multinode::EndpointError, "no adapter for endpoint type #{type}"
      end
      adapter.call(endpoint)
    end
  end
end
