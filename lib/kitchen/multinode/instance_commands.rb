# frozen_string_literal: true

require "kitchen/instance"
require_relative "api"
require_relative "context"
require_relative "errors"

module Kitchen
  module Multinode
    # `kitchen exec` and `kitchen login` for Native instances.
    #
    # Kitchen runs both through instance.transport.connection(state), which needs the
    # single-machine state keys (hostname, ...) a Native driver does not write: its nodes
    # are only in the inventory. Prepended to Kitchen::Instance, this module routes both
    # commands through Context and Connections when the driver is Native; Legacy
    # instances keep Kitchen's behaviour.
    #
    # Node selection: KITCHEN_NODE=node-a[,node-b]. `exec` defaults to every node;
    # `login` needs exactly one node and defaults to the topology controller (or the only
    # node).
    module InstanceCommands
      NODE_ENV = "KITCHEN_NODE"

      def remote_exec(command)
        return super unless API.native?(driver)

        context = Context.new(self, guest_state(:exec))
        names = InstanceCommands.selected_nodes(context) || context.node_names
        failures = []
        context.with_connections do |nodes|
          names.each do |name|
            info("Execute command on node #{name} of #{to_str}.")
            nodes.fetch(name).execute(command)
          rescue Kitchen::Transport::TransportFailed => e
            failures << [name, e]
          end
        end
        InstanceCommands.raise_failures!(failures, to_str)
      end

      def login
        return super unless API.native?(driver)

        state = guest_state(:login)
        raise UserError, "Instance #{to_str} has not yet been created" if state[:last_action].nil?

        context = Context.new(self, state)
        name = InstanceCommands.login_node(context)
        command = context.connection(name).login_command
        debug("Login command for node #{name}: #{command.command} #{command.arguments.join(" ")} " \
              "(Options: #{command.options})")
        Kernel.exec(*command.exec_args)
      end

      module_function

      # Node names from KITCHEN_NODE, or nil when it is not set.
      def selected_nodes(context)
        names = ENV.fetch(NODE_ENV, "").split(",").map(&:strip).reject(&:empty?).uniq
        return nil if names.empty?

        unknown = names - context.node_names
        unless unknown.empty?
          raise ConfigurationError, "#{NODE_ENV} names #{unknown.join(", ")}, not part of #{context.instance.to_str}; " \
                                    "nodes: #{context.node_names.join(", ")}"
        end
        names
      end

      def login_node(context)
        selected = selected_nodes(context)
        if selected
          return selected.first if selected.size == 1

          raise ConfigurationError, "kitchen login opens one node; #{NODE_ENV} names #{selected.join(", ")}"
        end

        controller = context.topology.controller&.name
        return controller if controller && context.node_names.include?(controller)
        return context.node_names.first if context.node_names.size == 1

        raise ConfigurationError, "#{context.instance.to_str} has nodes #{context.node_names.join(", ")} and no " \
                                  "controller; choose one with #{NODE_ENV}=<node> kitchen login #{context.instance_name}"
      end

      # One error for every failed node, after the command ran on all selected nodes.
      def raise_failures!(failures, instance)
        return nil if failures.empty?

        details = failures.map { |name, error| "node #{name}: #{error.message}" }
        raise Kitchen::Transport::TransportFailed.new(
          "command failed on #{failures.size} node(s) of #{instance}:\n  - #{details.join("\n  - ")}",
          failures.first.last.exit_code
        )
      end
    end
  end

  Instance.prepend(Multinode::InstanceCommands)
end
