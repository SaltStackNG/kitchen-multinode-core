# frozen_string_literal: true

require "kitchen"
require "kitchen/multinode"

module Kitchen
  # Prototype connection glue (stage 2). Contract, topology, capabilities and inventory
  # now come from Core (stage 3); per-node connections move into Core in stage 4.
  # Test-only code.
  module MultinodePrototype
    STATE_KEY = :multinode
    LEGACY_NODE = "default"

    # Maps a typed endpoint from inventory to the state keys a standard transport reads.
    ENDPOINT_ADAPTERS = {
      "local_dir" => ->(endpoint) { { mn_root: endpoint.fetch("path") } },
    }.freeze

    module_function

    def native?(plugin)
      Multinode::API.native?(plugin)
    end

    # Yields { node_name => connection } and always closes connections and per-node
    # transports, including when the block raises.
    def with_connections(instance, state)
      transports = {}
      connections = {}
      if native?(instance.driver)
        Multinode::Inventory.from_state(state).nodes.each do |name, node|
          transport = node_transport(instance)
          transports[name] = transport
          connections[name] = transport.connection(state.merge(endpoint_state(node)))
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

    def endpoint_state(node)
      type, endpoint = node.access.first
      adapter = ENDPOINT_ADAPTERS.fetch(type) do
        raise Multinode::EndpointError, "no adapter for endpoint type #{type}"
      end
      adapter.call(endpoint)
    end
  end
end
