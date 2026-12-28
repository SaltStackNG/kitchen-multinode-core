# frozen_string_literal: true

require "yaml"
require_relative "errors"
require_relative "requirements"
require_relative "schema"
require_relative "util"

module Kitchen
  module Multinode
    # Static capabilities of a Native plugin, loaded from the capabilities.yml it ships.
    class Capabilities
      SCHEMA = "capabilities.v1"
      PROBE = "probe"
      STATUSES = %w[available unavailable unknown].freeze

      attr_reader :plugin_type, :data

      def self.load(path, plugin_type:, plugin: nil)
        owner = plugin || plugin_type
        raise ContractViolation, "#{owner} declares no multinode_capabilities_path" if path.nil?

        data = begin
          YAML.safe_load_file(path)
        rescue Errno::ENOENT
          raise ContractViolation, "#{owner} capabilities file not found: #{path}"
        rescue Psych::Exception => e
          raise ContractViolation, "#{owner} capabilities file #{path} is not valid YAML: #{e.message}"
        end
        from_h(data, plugin_type:, source: "#{owner} capabilities (#{path})")
      end

      def self.from_h(data, plugin_type:, source: plugin_type)
        data = Schema.plain(data)
        Schema.validate!(SCHEMA, data, error_class: ContractViolation, subject: source)
        unless data["plugin_type"] == plugin_type
          raise ContractViolation, "#{source} declares plugin_type #{data["plugin_type"].inspect}, expected #{plugin_type.inspect}"
        end

        new(data)
      end

      def initialize(data)
        @data = Util.deep_freeze(data)
        @plugin_type = @data["plugin_type"]
        freeze
      end

      # :available, :unavailable or :probe for a requirement item.
      def status(item)
        value = if item.member
                  list = item.key ? @data.dig(item.section, item.key) : @data[item.section]
                  Array(list).include?(item.member)
                else
                  @data.dig(item.section, item.key)
                end
        return :probe if value == PROBE

        value == true ? :available : :unavailable
      end

      def default_kind
        @data.dig("compute", "default_kind")
      end

      # Driver: endpoint type => schema versions published for a kind.
      def endpoints_for(kind)
        @data.fetch("access", {}).fetch(kind.to_s, {})
      end

      # Transport: endpoint type => accepted schema versions.
      def accepts
        @data.fetch("accepts", {})
      end

      def operations
        @data.fetch("operations", [])
      end

      # Provisioner/verifier: declared requirements.
      def requirements(source:)
        Requirements.parse(@data["requires"], source:)
      end

      # Matches requirements against driver and transport capabilities before create.
      #
      # requirements: Requirements
      # topology:     Topology
      # driver:       Capabilities of the driver
      # probe:        callable(paths) => { path => "available" | "unavailable" | "unknown" },
      #               called once, only for capabilities declared as "probe"
      # transports:   { node_name => [transport_name, Capabilities or nil] }; nil means the
      #               transport publishes no capabilities, so compatibility is unknown
      #
      # Collects every problem and raises a single error; no fallback, no silent skip.
      class Matcher
        def self.check!(**kwargs)
          new(**kwargs).check!
        end

        def initialize(requirements:, topology:, driver:, probe:, transports:)
          @requirements = requirements
          @topology = topology
          @driver = driver
          @probe = probe
          @transports = transports
        end

        def check!
          capability_problems = check_infrastructure
          endpoint_problems = check_nodes
          unless capability_problems.empty?
            raise CapabilityError, report("required capabilities are not available",
              capability_problems + endpoint_problems)
          end
          raise EndpointError, report("transport and endpoints are incompatible", endpoint_problems) unless endpoint_problems.empty?

          true
        end

        private

        def check_infrastructure
          items = @requirements.infrastructure
          statuses = items.to_h { |item| [item, @driver.status(item)] }
          probed = probe_results(items.select { |item| statuses[item] == :probe })

          items.filter_map do |item|
            status, origin = if statuses[item] == :probe
                               [probed.fetch(item.path, "unknown"), "runtime probe"]
                             else
                               [statuses[item].to_s, "static capabilities"]
                             end
            next if status == "available"

            "#{item} required by #{item.sources.join(", ")}: #{status} (#{origin})"
          end
        end

        def probe_results(items)
          return {} if items.empty?

          paths = items.map(&:path).uniq
          results = @probe.call(paths)
          raise ContractViolation, "probe_capabilities must return a Hash, got #{results.class}" unless results.is_a?(Hash)

          results.to_h do |path, status|
            status = status.to_s
            unless STATUSES.include?(status)
              raise ContractViolation, "probe_capabilities returned #{status.inspect} for #{path}; expected one of #{STATUSES.join(", ")}"
            end

            [path.to_s, status]
          end
        end

        def check_nodes
          @topology.nodes.flat_map { |node| check_node(node) }
        end

        def check_node(node)
          name, transport = @transports.fetch(node.name)
          return ["node #{node.name}: transport #{name} publishes no capabilities; compatibility is unknown"] if transport.nil?

          kind = node.kind || @driver.default_kind
          offered = @driver.endpoints_for(kind)
          compatible = transport.accepts.any? { |type, versions| (Array(offered[type]) & versions).any? }
          problems = []
          unless compatible
            problems << "node #{node.name} (kind #{kind}): transport #{name} accepts #{describe(transport.accepts)}; " \
                        "driver offers #{offered.empty? ? "no endpoints" : describe(offered)}"
          end
          missing = @requirements.operations.reject { |item| transport.operations.include?(item.member) }
          missing.each do |item|
            problems << "node #{node.name}: transport #{name} does not support operation #{item.member} " \
                        "required by #{item.sources.join(", ")}"
          end
          problems
        end

        def describe(endpoints)
          endpoints.map { |type, versions| "#{type} v#{versions.join("/v")}" }.join(", ")
        end

        def report(title, problems)
          "#{title}:\n  - #{problems.join("\n  - ")}"
        end
      end
    end
  end
end
