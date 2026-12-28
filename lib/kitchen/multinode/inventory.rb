# frozen_string_literal: true

require "json"
require_relative "errors"
require_relative "schema"
require_relative "util"

module Kitchen
  module Multinode
    # Infrastructure data published by the driver.
    #
    # Kitchen state is the source of truth: the inventory lives under state[:multinode]
    # and is persisted by Kitchen itself. JSON is a derived export (#to_json).
    # Resource IDs for cleanup are driver-private and are not part of the inventory.
    class Inventory
      SCHEMA = "inventory.v1"
      SCHEMA_VERSION = 1
      STATE_KEY = :multinode
      # Endpoint types with a Core-defined schema, keyed by endpoint_schema version.
      ENDPOINT_SCHEMAS = {
        "ssh" => { 1 => "endpoint.ssh.v1" },
        "local" => { 1 => "endpoint.local.v1" },
      }.freeze
      SECRET_HINT = "\nSecrets must be passed as references in *_ref fields (for example key_ref, " \
                    "password_ref), never as values or key material."

      Node = Struct.new(:name, :kind, :platform, :internal_address, :access, keyword_init: true) do
        def endpoint(type)
          access[type.to_s]
        end

        def endpoint_types
          access.keys
        end
      end

      attr_reader :instance, :nodes

      # nodes: { name => { kind:, platform:, internal_address:, access: { type => {...} } } }
      def self.build(instance:, nodes:)
        from_h({ "schema_version" => SCHEMA_VERSION, "instance" => instance, "nodes" => nodes })
      end

      def self.from_h(data, subject: "inventory")
        data = Schema.plain(data)
        problems = Schema.errors(SCHEMA, data)
        unless problems.empty?
          hint = problems.any? { |p| p.include?("`not` schema") } ? SECRET_HINT : ""
          raise InventoryError, "#{subject} is invalid:\n  - #{problems.uniq.join("\n  - ")}#{hint}"
        end
        validate_endpoints!(data, subject)
        new(data)
      end

      # Returns nil when the state holds no inventory (nothing created yet, or Legacy).
      def self.from_state(state)
        data = state[STATE_KEY]
        data.nil? ? nil : from_h(data, subject: "inventory in Kitchen state")
      end

      def self.validate_endpoints!(data, subject)
        problems = data["nodes"].flat_map do |node, spec|
          spec["access"].flat_map do |type, endpoint|
            schema = ENDPOINT_SCHEMAS.dig(type, endpoint["endpoint_schema"])
            next [] unless schema

            Schema.errors(schema, endpoint).map { |message| "/nodes/#{node}/access/#{type}: #{message}" }
          end
        end
        raise InventoryError, "#{subject} is invalid:\n  - #{problems.join("\n  - ")}" unless problems.empty?
      end
      private_class_method :validate_endpoints!

      def initialize(data)
        @data = Util.deep_freeze(data)
        @instance = @data["instance"]
        @nodes = @data["nodes"].to_h do |name, spec|
          [name, Node.new(name:, kind: spec["kind"], platform: spec["platform"],
            internal_address: spec["internal_address"], access: spec["access"]).freeze]
        end.freeze
        freeze
      end

      def node(name)
        nodes.fetch(name.to_s) { raise InventoryError, "inventory of #{instance} has no node #{name.to_s.inspect}" }
      end

      def node_names
        nodes.keys
      end

      # Topology nodes not yet in the inventory (for example after a partial create).
      def missing_nodes(topology)
        topology.node_names - node_names
      end

      def complete?(topology)
        missing_nodes(topology).empty?
      end

      # Every inventory node must be declared in the topology and match its kind and platform.
      def validate_against!(topology)
        problems = nodes.values.flat_map do |node|
          declared = topology[node.name]
          next ["node #{node.name} is not declared in the topology"] unless declared

          mismatch = []
          mismatch << "node #{node.name}: kind #{node.kind} differs from requested #{declared.kind}" if declared.kind && declared.kind != node.kind
          mismatch << "node #{node.name}: platform #{node.platform} differs from requested #{declared.platform}" if declared.platform != node.platform
          mismatch
        end
        raise InventoryError, "inventory of #{instance} does not match the topology:\n  - #{problems.join("\n  - ")}" unless problems.empty?

        self
      end

      # Writes the inventory into Kitchen state; Kitchen persists it after the action.
      def store(state)
        state[STATE_KEY] = Kitchen::Util.symbolized_hash(to_h)
        state
      end

      def to_h
        @data
      end

      def to_json(*args)
        JSON.generate(to_h, *args)
      end
    end
  end
end
