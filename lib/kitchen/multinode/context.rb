# frozen_string_literal: true

require_relative "api"
require_relative "connections"
require_relative "errors"
require_relative "inventory"
require_relative "legacy"
require_relative "lifecycle_api"

module Kitchen
  module Multinode
    # Thin facade over a Kitchen instance and the state of the running action.
    #
    # It adds no lifecycle or state store of its own: the state hash is the one Kitchen
    # passes to the action and persists afterwards.
    #
    #   def call(state)
    #     multinode_context(state).with_connections do |nodes|
    #       nodes.each { |name, conn| conn.execute("hostname") }
    #     end
    #   end
    class Context
      attr_reader :instance, :state

      def initialize(instance, state)
        @instance = instance
        @state = state
      end

      def mode
        API.mode(instance.driver)
      end

      def native?
        mode == :native
      end

      def instance_name
        instance.name
      end

      def topology
        @topology ||= native? ? instance.driver.multinode_topology : Legacy.topology(instance)
      end

      # Current inventory from state (nil in Legacy mode).
      def inventory
        return nil unless native?

        @inventory ||= Inventory.from_state(state) or
          raise InventoryError, "#{instance.to_str} has no inventory in Kitchen state; run `kitchen create #{instance.name}`"
      end

      def node_names
        native? ? inventory.node_names : [Legacy::NODE]
      end

      def connections
        @connections ||= Connections.new(self)
      end

      def connection(node)
        connections.fetch(node)
      end

      # Yields Connections and closes every connection afterwards, also on error.
      def with_connections
        yield connections
      ensure
        @connections&.close
      end

      def lifecycle
        @lifecycle ||= LifecycleAPI.new(self)
      end

      # Re-reads the inventory after the driver changed it (for example after a reboot).
      def refresh!
        @inventory = nil
        self
      end
    end
  end
end
