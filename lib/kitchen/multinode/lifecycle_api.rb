# frozen_string_literal: true

require_relative "api"
require_relative "errors"
require_relative "requirements"

module Kitchen
  module Multinode
    # Node lifecycle operations for provisioners and verifiers, delegated to the driver.
    #
    # An operation runs only when the driver confirms the matching lifecycle capability
    # (statically, or through its runtime probe), only on nodes of the current instance,
    # and refreshes inventory and connections of the affected nodes afterwards.
    # It does not replace the Kitchen lifecycle (create, converge, verify, destroy).
    #
    # Driver methods (Native drivers implement those they declare as supported):
    #   reboot_node(node, state)
    #   stop_node(node, state)
    #   start_node(node, state)
    #   snapshot_node(node, name, state)
    #   restore_node(node, name, state)
    class LifecycleAPI
      OPERATIONS = %i[reboot stop start snapshot restore].freeze
      SNAPSHOT_NAME = /\A[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\z/

      def initialize(context)
        @context = context
        @probed = {}
      end

      def supported?(operation)
        operation = operation.to_sym
        raise ArgumentError, "unknown lifecycle operation #{operation}" unless OPERATIONS.include?(operation)
        return false unless @context.native?

        item = Requirements::Item.new(section: "lifecycle", key: operation.to_s, member: nil, sources: [])
        case driver.multinode_capabilities.status(item)
        when :available then true
        when :probe then probe(item.path)
        else false
        end
      end

      def reboot(*nodes)
        perform(:reboot, nodes)
      end

      def stop(*nodes)
        perform(:stop, nodes)
      end

      def start(*nodes)
        perform(:start, nodes)
      end

      def snapshot(*nodes, name:)
        perform(:snapshot, nodes, snapshot_name(name))
      end

      def restore(*nodes, name:)
        perform(:restore, nodes, snapshot_name(name))
      end

      private

      def driver
        @context.instance.driver
      end

      def perform(operation, nodes, *args)
        unless supported?(operation)
          raise CapabilityError, "lifecycle operation #{operation} is not supported by " \
                                 "#{API.plugin_label(driver)} for #{@context.instance.to_str}"
        end

        names = nodes.flatten.map(&:to_s)
        raise ArgumentError, "lifecycle operation #{operation} needs at least one node" if names.empty?

        foreign = names - @context.node_names
        unless foreign.empty?
          raise ConfigurationError, "#{foreign.join(", ")} not part of #{@context.instance.to_str}; " \
                                    "lifecycle operations are limited to the current instance"
        end

        method = :"#{operation}_node"
        unless driver.respond_to?(method)
          raise ContractViolation, "#{API.plugin_label(driver)} declares lifecycle.#{operation} but does not implement #{method}"
        end

        names.each do |name|
          @context.connections.reset(name)
          driver.public_send(method, name, *args, @context.state)
        end
        @context.refresh!.inventory
        names
      end

      def probe(path)
        return @probed[path] if @probed.key?(path)

        result = driver.probe_capabilities([path])
        status = result.is_a?(Hash) ? (result[path] || "unknown").to_s : nil
        unless %w[available unavailable unknown].include?(status)
          raise ContractViolation, "probe_capabilities returned #{status.inspect} for #{path}"
        end

        @probed[path] = status == "available"
      end

      def snapshot_name(name)
        name = name.to_s
        return name if name.match?(SNAPSHOT_NAME)

        raise ConfigurationError, "invalid snapshot name #{name.inspect}"
      end
    end
  end
end
