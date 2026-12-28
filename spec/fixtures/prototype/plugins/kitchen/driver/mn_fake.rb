# frozen_string_literal: true

require "fileutils"
require "kitchen/multinode_prototype"

module Kitchen
  module Driver
    # Fake Native driver: every node is a directory under .kitchen/mn_fake/<instance>/.
    class MnFake < Kitchen::Driver::Base
      include Kitchen::Multinode::Mixins::Driver

      kitchen_driver_api_version 2
      multinode_api_version 1
      multinode_capabilities_path File.expand_path("mn_fake_capabilities.yml", __dir__)

      # Driver-private state key with resource IDs for cleanup (not part of the inventory).
      RESOURCES_KEY = :mn_fake_resources

      default_config :api_version, nil
      default_config :fail_on_node, nil
      default_config :snapshot_probe, "unknown"

      # Lets a spec simulate a plugin built for another contract version.
      def multinode_api_version
        config[:api_version] || super
      end

      def probe_capabilities(paths)
        paths.to_h { |path| [path, path == "lifecycle.snapshot" ? config[:snapshot_probe] : "unknown"] }
      end

      def create(state)
        topology = multinode_preflight!
        resources = (state[RESOURCES_KEY] ||= [])
        nodes = Kitchen::Multinode::Schema.plain(state.dig(:multinode, :nodes) || {})

        topology.nodes.each do |node|
          next if nodes.key?(node.name)
          raise ActionFailed, "simulated failure creating #{node.name}" if node.name == config[:fail_on_node]

          dir = File.join(stand_root, node.name)
          FileUtils.mkdir_p(dir)
          # Record the resource ID immediately so a later failure still leaves it for cleanup.
          resources << dir
          nodes[node.name] = { "kind" => node.kind || multinode_capabilities.default_kind, "platform" => node.platform,
                               "access" => { "local_dir" => { "endpoint_schema" => 1, "path" => dir } } }
          Kitchen::Multinode::Inventory.build(instance: instance.name, nodes:).store(state)
        end
      end

      def destroy(state)
        Array(state[RESOURCES_KEY]).each { |dir| FileUtils.rm_rf(dir) }
        FileUtils.rm_rf(stand_root)
      end

      private

      def stand_root
        File.join(config[:kitchen_root], ".kitchen", "mn_fake", instance.name)
      end
    end
  end
end
