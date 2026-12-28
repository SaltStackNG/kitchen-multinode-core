# frozen_string_literal: true

require "kitchen"
require "kitchen/multinode"

module Kitchen
  module Verifier
    # Fake verifier: checks the marker on every node; fail_on_node simulates a failed check.
    class MnFake < Kitchen::Verifier::Base
      include Kitchen::Multinode::Mixins::Verifier

      multinode_api_version 1
      multinode_capabilities_path File.expand_path("mn_fake_capabilities.yml", __dir__)

      default_config :fail_on_node, nil

      def call(state)
        with_multinode_connections(state) do |nodes|
          nodes.each do |node, conn|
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
