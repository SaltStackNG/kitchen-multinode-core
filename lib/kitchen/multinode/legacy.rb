# frozen_string_literal: true

require "kitchen/version"
require_relative "api"
require_relative "capabilities"
require_relative "errors"
require_relative "requirements"
require_relative "topology"

module Kitchen
  module Multinode
    # Legacy mode: plugins without the multinode contract keep standard single-node
    # behaviour, and Core attributes no unconfirmed capabilities to them.
    module Legacy
      NODE = Topology::DEFAULT_NODE

      # Capabilities of standard Kitchen transports, verified for the listed Kitchen versions.
      # Anything not listed here is unknown.
      TRANSPORTS = {
        "Kitchen::Transport::Ssh" => {
          kitchen: [">= 4.3.0", "< 5"],
          capabilities: { "accepts" => { "ssh" => [1] }, "operations" => %w[execute upload download] },
        },
        "Kitchen::Transport::Exec" => {
          kitchen: [">= 4.3.0", "< 5"],
          # Kitchen::Transport::Exec implements no download.
          capabilities: { "accepts" => { "local" => [1] }, "operations" => %w[execute upload] },
        },
      }.freeze

      # What a Legacy driver confirms: it creates exactly one node.
      DRIVER_CAPABILITIES = { "topology" => { "single_node" => true } }.freeze

      # Kitchen requires every transport connection to implement execute and upload.
      KITCHEN_TRANSPORT_OPERATIONS = %w[execute upload].freeze

      module_function

      # Capabilities of a transport class: its own file when Native, the verified
      # registry entry when Legacy, nil when unknown.
      def transport_capabilities(klass)
        if klass.respond_to?(:multinode_api_version) && klass.multinode_api_version
          return Capabilities.load(klass.multinode_capabilities_path, plugin_type: "transport", plugin: klass.name)
        end

        entry = TRANSPORTS[klass.name]
        return nil unless entry && Gem::Requirement.new(*entry[:kitchen]).satisfied_by?(Gem::Version.new(Kitchen::VERSION))

        Capabilities.from_h({ "schema_version" => 1, "plugin_type" => "transport" }.merge(entry[:capabilities]),
          plugin_type: "transport", source: "verified capabilities of #{klass.name}")
      end

      def topology(instance)
        Topology.normalize(nil, platform: instance.platform.name)
      end

      # Rejects a Native provisioner/verifier combined with a Legacy driver that cannot
      # satisfy it. Runs while Kitchen loads the configuration (finalize_config!), the same
      # point at which Kitchen rejects other static configuration errors, so no resources
      # exist yet.
      def check!(instance, plugin)
        driver = instance.driver
        return if API.native?(driver)

        problems = topology_problems(driver, instance) + requirement_problems(plugin, instance)
        return if problems.empty?

        raise ConfigurationError, incompatibility_message(instance, plugin, problems)
      end

      # Problem = [kind, text]; kind selects the fix suggestion.
      def topology_problems(driver, instance)
        raw = driver[:topology]
        return [] if raw.nil? || raw.empty?

        topology = Topology.normalize(raw, platform: instance.platform.name)
        return [] unless topology.multi_node?

        [[:topology, "driver.topology declares #{topology.size} nodes, but this driver creates one node"]]
      end
      private_class_method :topology_problems

      def requirement_problems(plugin, instance)
        requirements = plugin.multinode_requirements
        problems = requirements.infrastructure.filter_map do |item|
          next if item.member.nil? && DRIVER_CAPABILITIES.dig(item.section, item.key) == true

          [:capability, "#{item} required by #{item.sources.join(", ")}: not confirmed by this driver"]
        end
        transport = instance.transport
        caps = transport_capabilities(transport.class)
        operations = caps ? caps.operations : KITCHEN_TRANSPORT_OPERATIONS
        requirements.operations.each do |item|
          next if operations.include?(item.member)

          problems << [:operation, "operation #{item.member} required by #{item.sources.join(", ")}: " \
                                   "not confirmed for transport #{API.plugin_label(transport)}"]
        end
        problems
      end
      private_class_method :requirement_problems

      def incompatibility_message(instance, plugin, problems)
        driver = API.plugin_label(instance.driver)
        role = plugin.respond_to?(:multinode_plugin_type) ? plugin.multinode_plugin_type : "plugin"
        kinds = problems.map(&:first).uniq
        fixes = []
        if kinds.include?(:topology)
          fixes << "use a driver that supports kitchen-multinode-core, or remove driver.topology " \
                   "(or reduce it to one node) for this suite"
        end
        if kinds.include?(:capability)
          fixes << "use a driver that supports kitchen-multinode-core and confirms the required capabilities, " \
                   "or a #{role} that does not require them"
        end
        if kinds.include?(:operation)
          missing = problems.select { |kind, _| kind == :operation }.map { |_, text| text[/\Aoperation (\S+)/, 1] }.uniq
          fixes << "use a transport that supports #{missing.join(", ")}, or a #{role} that does not require it"
        end

        <<~MESSAGE.chomp
          #{API.plugin_label(plugin)} cannot run with driver #{driver} in #{instance.to_str}:
            - #{problems.map(&:last).join("\n  - ")}
          The driver does not implement the kitchen-multinode-core contract (Legacy mode), so it provides
          a single node and confirms no multi-node capabilities.
          To fix:
            - #{fixes.join("\n  - ")}
          This check runs while Kitchen loads kitchen.yml, so every kitchen command fails until it is fixed.
        MESSAGE
      end
      private_class_method :incompatibility_message
    end
  end
end
