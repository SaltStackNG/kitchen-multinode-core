# frozen_string_literal: true

require "kitchen"
require "kitchen/multinode"

module Kitchen
  module Provisioner
    # Fake provisioner: writes a marker on every node through its own connection.
    # With exercise_lifecycle it also reboots node-a and snapshots/restores node-b.
    class MnFake < Kitchen::Provisioner::Base
      include Kitchen::Multinode::Mixins::Provisioner

      multinode_api_version 1
      multinode_capabilities_path File.expand_path("mn_fake_capabilities.yml", __dir__)

      default_config :exercise_lifecycle, false

      def call(state)
        context = multinode_context(state)
        context.with_connections do |nodes|
          nodes.each do |node, conn|
            info("Converging node #{node}")
            conn.execute("echo #{node} > converged-#{node}")
          end
          exercise_lifecycle(context) if config[:exercise_lifecycle]
        end
      rescue Kitchen::Transport::TransportFailed => e
        raise ActionFailed, e.message
      end

      private

      def exercise_lifecycle(context)
        lifecycle = context.lifecycle
        lifecycle.reboot("node-a")
        lifecycle.snapshot("node-b", name: "base")
        context.connection("node-b").execute("touch after-snapshot")
        lifecycle.restore("node-b", name: "base")
        # A fresh connection follows the restored endpoint.
        context.connection("node-b").execute("test ! -f after-snapshot && test -f converged-node-b")
        context.connection("node-b").execute("touch restored")
      end
    end
  end
end
