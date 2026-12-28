# frozen_string_literal: true

require "kitchen/util"
require_relative "plugin"
require_relative "../inventory"
require_relative "../legacy"
require_relative "../requirements"
require_relative "../topology"

module Kitchen
  module Multinode
    module Mixins
      # Native Driver contract.
      #
      # Lifecycle operations are optional; implement the ones declared in capabilities.yml:
      # reboot_node(node, state), stop_node(node, state), start_node(node, state),
      # snapshot_node(node, name, state), restore_node(node, name, state).
      #
      # Call #multinode_preflight! at the start of #create, before any resource exists:
      # it checks the contract version, normalizes and validates the topology and matches
      # all requirements against driver and transport capabilities.
      module Driver
        include Plugin

        def self.included(base)
          base.extend(Plugin::ClassMethods)
          return unless base.respond_to?(:default_config)

          base.default_config :topology, nil
          base.default_config :requires, nil
        end

        def multinode_plugin_type
          "driver"
        end

        # Backend-specific topology validation. Returns a list of problems (empty = valid).
        def validate_topology(_topology)
          []
        end

        # Runtime probe for capabilities declared as "probe". Must return
        # { path => "available" | "unavailable" | "unknown" }. The default confirms nothing.
        def probe_capabilities(paths)
          paths.to_h { |path| [path, "unknown"] }
        end

        def multinode_topology
          Topology.normalize(config[:topology], platform: instance.platform.name)
        end

        def multinode_preflight!
          API.check!(self)
          topology = multinode_topology
          problems = Array(validate_topology(topology))
          raise TopologyError, "topology is invalid:\n  - #{problems.join("\n  - ")}" unless problems.empty?

          Capabilities::Matcher.check!(
            requirements: multinode_requirements(topology),
            topology:,
            driver: multinode_capabilities,
            probe: method(:probe_capabilities),
            transports: multinode_node_transports(topology)
          )
          topology
        end

        def multinode_inventory(state)
          Inventory.from_state(state)
        end

        private

        def multinode_requirements(topology)
          requirements = Requirements.derive(topology)
            .merge(Requirements.parse(config[:requires], source: "driver.requires"))
          [instance.provisioner, instance.verifier].each do |plugin|
            next unless API.native?(plugin)

            API.check!(plugin)
            requirements = requirements.merge(plugin.multinode_requirements)
          end
          requirements
        end

        # { node_name => [transport_name, Capabilities or nil] }
        def multinode_node_transports(topology)
          default = instance.transport
          default_entry = [Kitchen::Util.snake_case(default.name), transport_capabilities(default.class)]
          topology.nodes.to_h do |node|
            name = node.transport_name
            [node.name, name.nil? ? default_entry : [name, transport_capabilities(transport_class(name))]]
          end
        end

        def transport_capabilities(klass)
          Legacy.transport_capabilities(klass)
        end

        # Resolves a per-node transport class the same way Kitchen loads plugins.
        def transport_class(name)
          require "kitchen/transport/#{name}"
          Kitchen::Transport.const_get(Kitchen::Util.camel_case(name))
        rescue LoadError, NameError => e
          raise ConfigurationError, "transport #{name.inspect} selected for a node could not be loaded: #{e.message}"
        end
      end
    end
  end
end
