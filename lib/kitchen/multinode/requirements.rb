# frozen_string_literal: true

require_relative "errors"
require_relative "schema"

module Kitchen
  module Multinode
    # Capabilities an instance requires, collected from the topology, the suite
    # (`driver.requires`) and Native provisioner/verifier plugins.
    class Requirements
      SCHEMA = "requirements.v1"

      # One required capability. `member` is set for list capabilities (compute.kinds, operations).
      Item = Struct.new(:section, :key, :member, :sources, keyword_init: true) do
        def path
          [section, key].compact.join(".")
        end

        def to_s
          member ? "#{path}[#{member}]" : path
        end
      end

      LIST_KEYS = { "compute" => ["kinds"] }.freeze
      TOP_LEVEL_LISTS = ["operations"].freeze

      def self.parse(raw, source:)
        data = Schema.plain(raw || {})
        Schema.validate!(SCHEMA, data, error_class: ConfigurationError, subject: "requirements from #{source}")
        new(items_from(data, source))
      end

      # Requirements implied by the topology itself.
      def self.derive(topology)
        data = { "topology" => { topology.multi_node? ? "multi_node" : "single_node" => true } }
        data["topology"]["mixed_platforms"] = true if topology.platforms.size > 1
        data["compute"] = { "kinds" => topology.kinds } unless topology.kinds.empty?
        data["compute"]["mixed"] = true if topology.kinds.size > 1
        new(items_from(data, "topology"))
      end

      def self.items_from(data, source)
        data.flat_map do |section, value|
          if TOP_LEVEL_LISTS.include?(section)
            value.map { |member| Item.new(section:, key: nil, member:, sources: [source]) }
          else
            value.flat_map do |key, flag|
              if LIST_KEYS.fetch(section, []).include?(key)
                flag.map { |member| Item.new(section:, key:, member:, sources: [source]) }
              else
                [Item.new(section:, key:, member: nil, sources: [source])]
              end
            end
          end
        end
      end
      private_class_method :items_from

      attr_reader :items

      def initialize(items = [])
        merged = items.each_with_object({}) do |item, acc|
          id = [item.section, item.key, item.member]
          acc[id] = acc.key?(id) ? acc[id].dup.tap { |i| i.sources = (i.sources + item.sources).uniq } : item
        end
        @items = merged.values.each { |item| item.sources.freeze }.map(&:freeze).freeze
        freeze
      end

      def merge(other)
        self.class.new(items + other.items)
      end

      def operations
        items.select { |item| item.section == "operations" }
      end

      def infrastructure
        items.reject { |item| item.section == "operations" }
      end

      def empty?
        items.empty?
      end
    end
  end
end
