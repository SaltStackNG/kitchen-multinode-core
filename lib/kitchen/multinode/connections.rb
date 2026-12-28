# frozen_string_literal: true

require "kitchen/plugin"
require "kitchen/util"
require_relative "api"
require_relative "endpoint_adapters"
require_relative "errors"
require_relative "legacy"

module Kitchen
  module Multinode
    # Connections to the nodes of one instance, by logical node name.
    #
    # Each node gets its own transport object: the SSH transport caches a single
    # connection and drops it whenever connection options change. Connections open
    # lazily, are cached per node and are all closed by #close, which Context#with_connections
    # calls even when the block raises.
    class Connections
      include Enumerable

      # Kitchen settings that a per-node transport of another type still needs.
      KITCHEN_KEYS = %i[kitchen_root test_base_path log_level].freeze

      def initialize(context)
        @context = context
        @connections = {}
        @transports = {}
        @legacy_opened = false
      end

      def node_names
        @context.node_names
      end

      def fetch(node)
        name = node.to_s
        @connections[name] ||= open(name)
      end
      alias_method :[], :fetch

      def each
        return enum_for(:each) unless block_given?

        node_names.each { |name| yield name, fetch(name) }
      end

      # Closes the connection (and per-node transport) of one node, or of all nodes.
      # The next #fetch reconnects using the current inventory.
      def reset(node = nil)
        node.nil? ? close : close_node(node.to_s)
      end

      def close
        (@connections.keys | @transports.keys).each { |name| close_node(name) }
        if @legacy_opened
          safely("transport of #{@context.instance.to_str}") { @context.instance.transport.cleanup! }
          @legacy_opened = false
        end
        nil
      end

      private

      def open(name)
        return open_legacy(name) unless @context.native?

        node = @context.inventory.node(name)
        transport = (@transports[name] ||= build_transport(name))
        type, endpoint = select_endpoint(node, transport)
        if API.native?(transport)
          API.check!(transport)
          problems = Array(transport.validate_endpoint(type, endpoint))
          raise EndpointError, "node #{name}: #{type} endpoint rejected by #{API.plugin_label(transport)}:\n  - #{problems.join("\n  - ")}" unless problems.empty?

          transport.connection_for(name, type, endpoint, @context.state)
        else
          transport.connection(@context.state.merge(EndpointAdapters.state_for(type, endpoint)))
        end
      end

      def open_legacy(name)
        unless name == Legacy::NODE
          raise ConfigurationError, "node #{name.inspect} does not exist: a Legacy driver provides only #{Legacy::NODE.inspect}"
        end

        @legacy_opened = true
        @context.instance.transport.connection(@context.state)
      end

      def build_transport(name)
        template = @context.instance.transport
        base = template.instance_variable_get(:@provided_config)
        raise Kitchen::ClientError, "unsupported Test Kitchen #{Kitchen::VERSION}: transport configuration is not accessible" unless base.is_a?(Hash)

        default_name = Kitchen::Util.snake_case(template.class.name.split("::").last)
        override = @context.topology[name]&.transport
        plugin, config = if override.nil?
                           [default_name, base.dup]
                         else
                           plugin = override["name"]
                           start = plugin == default_name ? base.dup : base.slice(*KITCHEN_KEYS)
                           [plugin, start.merge(Kitchen::Util.symbolized_hash(override))]
                         end
        # Kitchen writes defaults into the hash it receives, hence the copies above.
        Kitchen::Plugin.load(Kitchen::Transport, plugin, config).finalize_config!(@context.instance)
      end

      # First endpoint type, in the transport's order of preference, that the node offers
      # with an accepted schema version.
      def select_endpoint(node, transport)
        capabilities = Legacy.transport_capabilities(transport.class)
        if capabilities.nil?
          raise EndpointError, "node #{node.name}: transport #{API.plugin_label(transport)} publishes no capabilities; compatibility is unknown"
        end

        capabilities.accepts.each do |type, versions|
          endpoint = node.endpoint(type)
          return [type, endpoint] if endpoint && versions.include?(endpoint["endpoint_schema"])
        end
        offered = node.access.map { |type, ep| "#{type} v#{ep["endpoint_schema"]}" }.join(", ")
        accepted = capabilities.accepts.map { |type, versions| "#{type} v#{versions.join("/v")}" }.join(", ")
        raise EndpointError, "node #{node.name}: transport #{API.plugin_label(transport)} accepts #{accepted}; inventory offers #{offered}"
      end

      def close_node(name)
        connection = @connections.delete(name)
        transport = @transports.delete(name)
        safely("connection to node #{name}") { connection&.close }
        safely("transport of node #{name}") { transport&.cleanup! }
      end

      # Kitchen's own masking; also covers messages that embed a connection object, whose
      # #inspect includes the SSH password.
      MASKED_KEYS = %w[password ssh_http_proxy_password].freeze

      # Cleanup must not hide the error that triggered it, nor stop closing other nodes.
      def safely(what)
        yield
      rescue ::StandardError => e
        message = Kitchen::Util.mask_values(e.message, MASKED_KEYS)
        @context.instance.logger.warn("Failed to close #{what}: #{e.class}: #{message}")
      end
    end
  end
end
