# frozen_string_literal: true

require_relative "errors"
require_relative "schema"
require_relative "util"

module Kitchen
  module Multinode
    # Normalized, immutable topology of one Kitchen instance.
    #
    # Inheritance: Kitchen already deep-merges driver configuration from the common,
    # platform and suite levels; `defaults` then applies to every node and a node's own
    # settings win. Node platform defaults to the instance platform.
    class Topology
      SCHEMA = "topology.v1"
      DEFAULT_NODE = "default"
      MEMORY_UNITS = { "Ki" => 1024, "Mi" => 1024**2, "Gi" => 1024**3, "Ti" => 1024**4 }.freeze

      Node = Struct.new(:name, :kind, :cpus, :memory, :platform, :transport, :options, :controller,
        keyword_init: true) do
        # Memory in bytes, or nil when not requested.
        def memory_bytes
          return nil unless memory

          value, unit = memory.match(/\A(\d+)(Ki|Mi|Gi|Ti)\z/).captures
          Integer(value) * MEMORY_UNITS.fetch(unit)
        end

        # Name of the transport selected for this node, or nil for the instance default.
        def transport_name
          transport && transport["name"]
        end

        alias_method :controller?, :controller
      end

      attr_reader :nodes, :controller

      # raw: driver config[:topology] (symbol or string keys, may be nil).
      # A Native driver without a topology gets one node named "default".
      def self.normalize(raw, platform:)
        data = Schema.plain(raw.nil? || raw.empty? ? { nodes: { DEFAULT_NODE => nil } } : raw)
        Schema.validate!(SCHEMA, data, error_class: TopologyError, subject: "topology")

        controller = data["controller"]
        if controller && !data["nodes"].key?(controller)
          raise TopologyError, "topology is invalid:\n  - controller #{controller.inspect} is not a declared node"
        end

        defaults = data["defaults"] || {}
        nodes = data["nodes"].map do |name, settings|
          build_node(name, merge(defaults, settings || {}), platform, name == controller)
        end
        new(nodes)
      end

      def self.build_node(name, settings, platform, controller)
        Node.new(
          name: name.freeze,
          kind: settings["kind"],
          cpus: settings["cpus"],
          memory: settings["memory"],
          platform: settings["platform"] || platform,
          transport: Util.deep_freeze(settings["transport"]),
          options: Util.deep_freeze(settings["options"] || {}),
          controller:
        ).freeze
      end
      private_class_method :build_node

      def self.merge(base, override)
        base.merge(override) do |_key, old, new|
          old.is_a?(Hash) && new.is_a?(Hash) ? merge(old, new) : new
        end
      end
      private_class_method :merge


      def initialize(nodes)
        @nodes = nodes.freeze
        @by_name = nodes.to_h { |node| [node.name, node] }.freeze
        @controller = nodes.find(&:controller?)
        freeze
      end

      def [](name)
        @by_name[name.to_s]
      end

      def fetch(name)
        @by_name.fetch(name.to_s) { raise TopologyError, "unknown node #{name.to_s.inspect}" }
      end

      def node_names
        @by_name.keys
      end

      def size
        nodes.size
      end

      def multi_node?
        size > 1
      end

      def platforms
        nodes.map(&:platform).uniq
      end

      # Kinds requested explicitly; nodes without a kind let the driver choose.
      def kinds
        nodes.filter_map(&:kind).uniq
      end
    end
  end
end
