# frozen_string_literal: true

require "kitchen"
require "kitchen/multinode"

module Kitchen
  module Verifier
    # Runs a standard (non-Native) verifier once per node of a multi-node instance.
    #
    #   verifier:
    #     name: multinode
    #     delegate: { name: inspec }               # any standard verifier and its settings
    #     nodes: [node-a, node-b]                  # default: every node
    #     node_config:                             # per-node settings merged over delegate
    #       node-a: { inspec_tests: [test/node-a] }
    #
    # Standard verifiers read single-machine connection data from the instance transport
    # and the Kitchen state, which a Native driver does not write. For every node the
    # delegate gets a copy of the state extended with the node's endpoint, mapped by the
    # Core endpoint adapters, and `multinode_node: <name>`. "%{node}" in delegate string
    # settings is replaced with the node name (for example in report paths). Every node is
    # verified; failures are reported together.
    #
    # Passwords are never handed to the delegate: Kitchen's shell verifier logs and
    # exports the state, kitchen-inspec logs its options at debug level. Nodes need an
    # endpoint the instance transport accepts that has a Core adapter (ssh v1 with key_ref,
    # local v1) and no per-node transport override.
    class Multinode < Kitchen::Verifier::Base
      kitchen_verifier_api_version 1
      plugin_version Kitchen::Multinode::VERSION

      default_config :delegate, nil
      default_config :nodes, nil
      default_config :node_config, {}

      # Kitchen settings a delegate verifier needs (set by Kitchen on this verifier).
      KITCHEN_KEYS = %i[kitchen_root test_base_path log_level debug].freeze
      # kitchen-inspec settings that would send every node's checks to one machine.
      INSPEC_HOST_KEYS = %i[host port].freeze
      NODE_PLACEHOLDER = "%{node}"
      DELEGATE_LOCKS = Hash.new { |hash, klass| hash[klass] = Mutex.new }
      DELEGATE_LOCKS_GUARD = Mutex.new

      # Static checks run while Kitchen loads kitchen.yml, before any resource exists. An
      # invalid topology is left to the driver preflight in create, which reports it.
      def finalize_config!(instance)
        super
        validate_delegate!
        begin
          topology
        rescue Kitchen::Multinode::TopologyError
          return self
        end
        validate_nodes!
        validate_transport!
        verified_nodes.each { |node| delegate_for(node) }
        self
      end

      def call(state)
        context = Kitchen::Multinode::Context.new(instance, state)
        failures = []
        verified_nodes.each do |node|
          delegate = delegate_for(node)
          info("Verifying node #{node} of #{instance.to_str} with #{delegate.name}")
          node_state = node_state(context, node)
          with_delegate_lock(delegate) { delegate.call(node_state) }
        rescue Kitchen::ActionFailed, Kitchen::Transport::TransportFailed => e
          error("Verification of node #{node} failed: #{e.message}")
          failures << "node #{node}: #{e.message}"
        end
        return if failures.empty?

        raise ActionFailed, "verification failed on #{failures.size} node(s) of #{instance.to_str}:\n  - #{failures.join("\n  - ")}"
      end

      private

      def topology
        @topology ||= if Kitchen::Multinode::API.native?(instance.driver)
                        instance.driver.multinode_topology
                      else
                        Kitchen::Multinode::Legacy.topology(instance)
                      end
      end

      def delegate_for(node)
        (@delegates ||= {})[node] ||= build_delegate(node)
      end

      def verified_nodes
        @verified_nodes ||= config[:nodes].nil? ? topology.node_names : Array(config[:nodes]).map(&:to_s)
      end

      def delegate_config
        Kitchen::Util.symbolized_hash(config[:delegate].to_h)
      end

      def node_config
        config[:node_config].to_h.to_h { |node, settings| [node.to_s, Kitchen::Util.symbolized_hash(settings.to_h)] }
      end

      def validate_delegate!
        name = delegate_config[:name]
        problem!("verifier.delegate.name must name a standard Kitchen verifier") unless name.is_a?(String) && !name.empty?
        problem!("verifier.delegate cannot be multinode itself") if name == "multinode"
        return unless name == "inspec"

        [["verifier.delegate", delegate_config], *node_config.map { |node, s| ["verifier.node_config.#{node}", s] }].each do |where, settings|
          keys = INSPEC_HOST_KEYS & settings.keys
          next if keys.empty?

          problem!("#{where} sets #{keys.join(", ")}: kitchen-inspec would check every node on that machine; " \
                   "the multinode verifier selects the machine per node")
        end
      end

      def validate_nodes!
        all = topology.node_names
        problem!("verifier.nodes is empty") if verified_nodes.empty?
        unknown = (verified_nodes | node_config.keys) - all
        problem!("verifier.nodes/node_config name #{unknown.join(", ")}, not declared in the topology (#{all.join(", ")})") unless unknown.empty?

        overridden = verified_nodes.select { |node| topology[node]&.transport }
        return if overridden.empty?

        problem!("node(s) #{overridden.join(", ")} use a per-node transport; standard verifiers always connect " \
                 "through the instance transport, so these nodes cannot be verified with verifier multinode")
      end

      def validate_transport!
        return unless Kitchen::Multinode::API.native?(instance.driver)

        types = adapted_endpoint_types
        return unless types.empty?

        problem!("transport #{Kitchen::Multinode::API.plugin_label(instance.transport)} accepts no endpoint type " \
                 "standard verifiers can use (#{Kitchen::Multinode::EndpointAdapters::REGISTRY.keys.join(", ")})")
      end

      # { type => versions } the instance transport accepts and Core can map to state keys.
      def adapted_endpoint_types
        caps = Kitchen::Multinode::Legacy.transport_capabilities(instance.transport.class)
        return {} if caps.nil?

        caps.accepts.to_h do |type, versions|
          [type, versions.select { |v| Kitchen::Multinode::EndpointAdapters::REGISTRY.dig(type, v) }]
        end.reject { |_, versions| versions.empty? }
      end

      def build_delegate(node)
        settings = deep_merge(delegate_config, node_config.fetch(node, {}))
        settings = substitute_node(settings, node)
        KITCHEN_KEYS.each { |key| settings[key] = config[key] unless settings.key?(key) || config[key].nil? }
        delegate = Kitchen::Plugin.load(Kitchen::Verifier, settings.delete(:name), settings)
        if Kitchen::Multinode::API.native?(delegate)
          problem!("#{Kitchen::Multinode::API.plugin_label(delegate)} is a Native verifier; " \
                   "use it directly instead of through verifier multinode")
        end
        delegate.finalize_config!(instance)
      end

      # Copy of the state with the node's endpoint as standard transport keys. Never
      # persisted: Kitchen stores the original state hash.
      def node_state(context, node)
        return state_for_legacy(context, node) unless context.native?

        entry = context.inventory.node(node)
        type, endpoint = adapted_endpoint_types.lazy.filter_map do |t, versions|
          ep = entry.endpoint(t)
          [t, ep] if ep && versions.include?(ep["endpoint_schema"])
        end.first
        if endpoint.nil?
          raise Kitchen::Multinode::EndpointError,
            "node #{node}: no endpoint usable by standard verifiers through transport " \
            "#{Kitchen::Multinode::API.plugin_label(instance.transport)}; inventory offers #{entry.endpoint_types.join(", ")}"
        end

        context.state.merge(Kitchen::Multinode::EndpointAdapters.state_for(type, without_password(node, type, endpoint)))
          .merge(multinode_node: node)
      end

      def state_for_legacy(context, node)
        context.state.merge(multinode_node: node)
      end

      def without_password(node, type, endpoint)
        return endpoint unless endpoint.key?("password_ref")
        unless endpoint.key?("key_ref")
          raise Kitchen::Multinode::EndpointError,
            "node #{node}: #{type} endpoint offers only password_ref; verifier multinode never hands passwords " \
            "to standard verifiers (they log or export their state), publish a key_ref"
        end

        endpoint.except("password_ref")
      end

      # Kitchen serializes an action of a plugin class declared with no_parallel_for by the
      # class of instance.verifier, which is this adapter; apply the delegate's declaration.
      def with_delegate_lock(delegate, &block)
        return yield unless Array(delegate.class.serial_actions).include?(:verify)

        lock = DELEGATE_LOCKS_GUARD.synchronize { DELEGATE_LOCKS[delegate.class] }
        lock.synchronize(&block)
      end

      def deep_merge(base, override)
        base.merge(override) { |_k, old, new| old.is_a?(Hash) && new.is_a?(Hash) ? deep_merge(old, new) : new }
      end

      def substitute_node(value, node)
        case value
        when Hash then value.transform_values { |v| substitute_node(v, node) }
        when Array then value.map { |v| substitute_node(v, node) }
        when String then value.gsub(NODE_PLACEHOLDER, node)
        else value
        end
      end

      def problem!(message)
        raise Kitchen::Multinode::ConfigurationError, "verifier multinode in #{instance.to_str}: #{message}"
      end
    end
  end
end
