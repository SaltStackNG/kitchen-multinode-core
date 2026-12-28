# frozen_string_literal: true

require "kitchen"
require "kitchen/multinode"

module Kitchen
  module Multinode
    module ContractTesting
      # One broken contract rule.
      Violation = Struct.new(:rule, :message, keyword_init: true) do
        def to_s
          "#{rule}: #{message}"
        end
      end

      # Static contract checks for Native plugins. They inspect the plugin class and call
      # side-effect-free contract methods; no infrastructure is used. Plain Ruby, so they
      # work outside RSpec too:
      #
      #   Kitchen::Multinode::ContractTesting::Checks.for(MyDriver).violations
      module Checks
        TYPES = {
          "driver" => [Kitchen::Driver::Base, "Driver"],
          "transport" => [Kitchen::Transport::Base, "Transport"],
          "provisioner" => [Kitchen::Provisioner::Base, "Provisioner"],
          "verifier" => [Kitchen::Verifier::Base, "Verifier"],
        }.freeze

        # options: sample_endpoints: { type => endpoint } for transports with custom endpoint types.
        def self.for(plugin_class, config: {}, **options)
          type = TYPES.find { |_, (base, _)| plugin_class <= base }&.first
          raise ArgumentError, "#{plugin_class} is not a Kitchen driver, transport, provisioner or verifier" unless type

          const_get(TYPES.fetch(type).last).new(plugin_class, config:, **options)
        end

        # Rules shared by every plugin type.
        class Base
          COMMON_RULES = %i[api_version mixin capabilities].freeze

          attr_reader :plugin_class

          def initialize(plugin_class, config: {})
            @plugin_class = plugin_class
            @config = config
          end

          def plugin_type
            raise NotImplementedError
          end

          def rules
            COMMON_RULES + self.class::RULES
          end

          # All violations, or those of one rule.
          def violations(rule = nil)
            selected = rule ? [rule.to_sym] : rules
            selected.flat_map do |name|
              raise ArgumentError, "unknown rule #{name}" unless rules.include?(name)

              # Not Array(): it would turn a single Violation struct into its fields.
              result = run_rule(name)
              result.is_a?(Array) ? result.compact : [result].compact
            end
          end

          def valid?
            violations.empty?
          end

          private

          def run_rule(name)
            send(:"check_#{name}")
          rescue ::StandardError => e
            violation(name, "raised #{e.class}: #{e.message}")
          end

          def violation(rule, message)
            Violation.new(rule:, message:)
          end

          def plugin
            @plugin ||= plugin_class.new(@config.dup)
          end

          def capabilities
            plugin.multinode_capabilities
          end

          def check_api_version
            version = plugin_class.respond_to?(:multinode_api_version) ? plugin_class.multinode_api_version : nil
            return violation(:api_version, "declares no multinode_api_version") if version.nil?
            return nil if API.supported?(version)

            violation(:api_version, "declares multinode API #{version.inspect}; installed Core supports #{API::SUPPORTED_VERSIONS.inspect}")
          end

          def check_mixin
            base, mixin_name = TYPES.fetch(plugin_type)
            mixin = Mixins.const_get(mixin_name)
            problems = []
            problems << violation(:mixin, "does not inherit from #{base}") unless plugin_class <= base
            problems << violation(:mixin, "does not include #{mixin}") unless plugin_class.include?(mixin)
            problems
          end

          def check_capabilities
            path = plugin_class.respond_to?(:multinode_capabilities_path) ? plugin_class.multinode_capabilities_path : nil
            return violation(:capabilities, "declares no multinode_capabilities_path") if path.nil?
            return violation(:capabilities, "capabilities file #{path} does not exist") unless File.file?(path)

            Capabilities.load(path, plugin_type:, plugin: plugin_class.name)
            nil
          rescue ContractViolation => e
            violation(:capabilities, e.message)
          end

          def string_list?(value)
            value.is_a?(Array) && value.all?(String)
          end
        end

        class Driver < Base
          RULES = %i[topology_validation probe lifecycle_methods access].freeze
          LIFECYCLE_ARITY = { "reboot" => 2, "stop" => 2, "start" => 2, "snapshot" => 3, "restore" => 3 }.freeze

          def plugin_type
            "driver"
          end

          private

          def sample_topologies
            kind = capabilities.default_kind
            [
              Topology.normalize({ nodes: { "node-a" => { kind: } } }, platform: "contract"),
              Topology.normalize({ nodes: { "node-a" => { kind: }, "node-b" => { kind: } } }, platform: "contract"),
            ]
          end

          def check_topology_validation
            sample_topologies.filter_map do |topology|
              result = plugin.validate_topology(topology)
              next if string_list?(result)

              violation(:topology_validation, "validate_topology must return an Array of String problems, got #{result.inspect}")
            end
          end

          def probe_paths
            data = capabilities.data
            %w[topology network lifecycle storage].flat_map do |section|
              (data[section] || {}).select { |_, flag| flag == Capabilities::PROBE }.keys.map { |key| "#{section}.#{key}" }
            end + (data.dig("compute", "mixed") == Capabilities::PROBE ? ["compute.mixed"] : [])
          end

          def check_probe
            paths = probe_paths
            return nil if paths.empty?

            result = plugin.probe_capabilities(paths)
            return violation(:probe, "probe_capabilities must return a Hash, got #{result.class}") unless result.is_a?(Hash)

            result.filter_map do |path, status|
              next if Capabilities::STATUSES.include?(status.to_s)

              violation(:probe, "probe_capabilities returned #{status.inspect} for #{path}; expected one of #{Capabilities::STATUSES.join(", ")}")
            end
          end

          def check_lifecycle_methods
            (capabilities.data["lifecycle"] || {}).filter_map do |operation, flag|
              next if flag == false || !LIFECYCLE_ARITY.key?(operation)

              method = :"#{operation}_node"
              next violation(:lifecycle_methods, "declares lifecycle.#{operation} but does not implement #{method}") unless plugin_class.method_defined?(method)

              arity = plugin_class.instance_method(method).arity
              expected = LIFECYCLE_ARITY.fetch(operation)
              next if arity == expected || (arity.negative? && arity.abs - 1 <= expected)

              violation(:lifecycle_methods, "#{method} must accept #{expected} arguments, accepts #{arity}")
            end
          end

          def check_access
            compute = capabilities.data["compute"]
            problems = []
            unless compute["kinds"].include?(compute["default_kind"])
              problems << violation(:access, "default_kind #{compute["default_kind"]} is not listed in compute.kinds")
            end
            compute["kinds"].each do |kind|
              next unless capabilities.endpoints_for(kind).empty?

              problems << violation(:access, "kind #{kind} publishes no endpoints in access, so its nodes are unreachable")
            end
            problems
          end
        end

        class Transport < Base
          RULES = %i[endpoint_validation connection_for].freeze

          # Valid sample endpoints for Core endpoint types; plugins pass samples for custom types.
          CORE_SAMPLES = {
            "ssh" => { "endpoint_schema" => 1, "host" => "192.0.2.10", "port" => 22, "user" => "kitchen" },
            "local" => { "endpoint_schema" => 1 },
          }.freeze

          def initialize(plugin_class, config: {}, sample_endpoints: {})
            super(plugin_class, config:)
            @samples = CORE_SAMPLES.merge(Schema.plain(sample_endpoints))
          end

          def plugin_type
            "transport"
          end

          private

          def check_endpoint_validation
            capabilities.accepts.flat_map do |type, versions|
              sample = @samples[type]
              unless sample
                next [violation(:endpoint_validation, "no sample endpoint for accepted type #{type}; pass sample_endpoints")]
              end

              versions.filter_map do |version|
                result = plugin.validate_endpoint(type, sample.merge("endpoint_schema" => version))
                next if string_list?(result)

                violation(:endpoint_validation, "validate_endpoint must return an Array of String problems, got #{result.inspect}")
              end
            end
          end

          def check_connection_for
            return nil unless plugin_class.instance_method(:connection_for).owner == Mixins::Transport

            capabilities.accepts.flat_map do |type, versions|
              versions.filter_map do |version|
                next if EndpointAdapters::REGISTRY.dig(type, version)

                violation(:connection_for, "accepts #{type} v#{version}, which has no Core endpoint adapter; implement connection_for")
              end
            end
          end
        end

        class Provisioner < Base
          RULES = %i[requirements].freeze

          def plugin_type
            "provisioner"
          end

          private

          def check_requirements
            result = plugin.multinode_requirements
            return nil if result.is_a?(Requirements)

            violation(:requirements, "multinode_requirements must return Kitchen::Multinode::Requirements, got #{result.class}")
          rescue ConfigurationError => e
            violation(:requirements, e.message)
          end
        end

        class Verifier < Provisioner
          def plugin_type
            "verifier"
          end
        end
      end
    end
  end
end
