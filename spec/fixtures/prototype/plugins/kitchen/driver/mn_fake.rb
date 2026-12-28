# frozen_string_literal: true

require "fileutils"
require "kitchen/multinode_prototype"

module Kitchen
  module Driver
    # Fake Native driver: every node is a directory under .kitchen/mn_fake/<instance>/.
    class MnFake < Kitchen::Driver::Base
      kitchen_driver_api_version 2

      default_config :topology, {}
      default_config :api_version, 1
      default_config :fail_on_node, nil

      def multinode_api_version
        config[:api_version]
      end

      def create(state)
        topology = MultinodePrototype.preflight!(self, config[:topology])
        nodes = (state[MultinodePrototype::STATE_KEY] ||= { schema_version: 1, nodes: {} })[:nodes]

        topology.each_key do |node|
          next if nodes.key?(node.to_sym)
          raise ActionFailed, "simulated failure creating #{node}" if node == config[:fail_on_node]

          dir = File.join(stand_root, node)
          FileUtils.mkdir_p(dir)
          # Record the resource ID immediately so a later failure still leaves it for cleanup.
          nodes[node.to_sym] = { kind: "fake", resource_id: dir, access: { local_dir: { path: dir } } }
        end
      end

      def destroy(state)
        MultinodePrototype.nodes(state).each_value { |data| FileUtils.rm_rf(data[:resource_id]) }
        FileUtils.rm_rf(stand_root)
      end

      private

      def stand_root
        File.join(config[:kitchen_root], ".kitchen", "mn_fake", instance.name)
      end
    end
  end
end
