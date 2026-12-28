# frozen_string_literal: true

require "kitchen/multinode_prototype"

module Kitchen
  module Provisioner
    # Fake provisioner: writes a marker file on every node through its own connection.
    class MnFake < Kitchen::Provisioner::Base
      def call(state)
        MultinodePrototype.with_connections(instance, state) do |connections|
          connections.each do |node, conn|
            info("Converging node #{node}")
            conn.execute("echo #{node} > converged-#{node}")
          end
        end
      rescue Kitchen::Transport::TransportFailed => e
        raise ActionFailed, e.message
      end
    end
  end
end
