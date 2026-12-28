# frozen_string_literal: true

require "kitchen/multinode_prototype"

module Kitchen
  module Verifier
    # Fake verifier: checks the marker on every node; fail_on_node simulates a failed check.
    class MnFake < Kitchen::Verifier::Base
      default_config :fail_on_node, nil

      def call(state)
        MultinodePrototype.with_connections(instance, state) do |connections|
          connections.each do |node, conn|
            info("Verifying node #{node}")
            conn.execute("test -f converged-#{node}")
            raise ActionFailed, "simulated check failure on #{node}" if node == config[:fail_on_node]
          end
        end
      rescue Kitchen::Transport::TransportFailed => e
        raise ActionFailed, e.message
      end
    end
  end
end
