# frozen_string_literal: true

require "fileutils"
require "kitchen"
require "kitchen/multinode"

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
      # Runtime probe answer for snapshot/restore.
      default_config :snapshot_probe, "unknown"

      # Lets a spec simulate a plugin built for another contract version.
      def multinode_api_version
        config[:api_version] || super
      end

      def probe_capabilities(paths)
        paths.to_h { |path| [path, path.match?(/\Alifecycle\.(snapshot|restore)\z/) ? config[:snapshot_probe] : "unknown"] }
      end

      def create(state)
        topology = multinode_preflight!
        nodes = Kitchen::Multinode::Schema.plain(state.dig(:multinode, :nodes) || {})

        topology.nodes.each do |node|
          next if nodes.key?(node.name)
          raise ActionFailed, "simulated failure creating #{node.name}" if node.name == config[:fail_on_node]

          dir = make_dir(File.join(stand_root, node.name), state)
          kind = node.kind || multinode_capabilities.default_kind
          nodes[node.name] = { "kind" => kind, "platform" => node.platform, "access" => access(kind, dir) }
          publish(state, nodes)
        end
      end

      def destroy(state)
        Array(state[RESOURCES_KEY]).each { |dir| FileUtils.rm_rf(dir) }
        FileUtils.rm_rf(stand_root)
      end

      def reboot_node(node, state)
        File.write(File.join(node_dir(node, state), "rebooted"), "")
      end

      def snapshot_node(node, name, state)
        target = make_dir(File.join(stand_root, "snapshots", node, name), state)
        FileUtils.cp_r(File.join(node_dir(node, state), "."), target)
      end

      # Restores into a new directory, so the node endpoint changes, as an IP may after a
      # real restore.
      def restore_node(node, name, state)
        source = File.join(stand_root, "snapshots", node, name)
        raise ActionFailed, "no snapshot #{name} of #{node}" unless File.directory?(source)

        target = make_dir(File.join(stand_root, "#{node}-restored-#{name}"), state)
        FileUtils.cp_r(File.join(source, "."), target)
        nodes = Kitchen::Multinode::Schema.plain(state.dig(:multinode, :nodes))
        nodes[node]["access"]["local_dir"]["path"] = target
        publish(state, nodes)
      end

      private

      # Kind fake_local publishes a Core local v1 endpoint (standard exec transport); kind
      # fake a custom local_dir endpoint (mn_local transport).
      def access(kind, dir)
        return { "local" => { "endpoint_schema" => 1 } } if kind == "fake_local"

        { "local_dir" => { "endpoint_schema" => 1, "path" => dir } }
      end

      def make_dir(dir, state)
        FileUtils.mkdir_p(dir)
        # Record the resource ID immediately so a later failure still leaves it for cleanup.
        (state[RESOURCES_KEY] ||= []) << dir
        dir
      end

      def publish(state, nodes)
        Kitchen::Multinode::Inventory.build(instance: instance.name, nodes:).store(state)
      end

      def node_dir(node, state)
        multinode_inventory(state).node(node).endpoint("local_dir").fetch("path")
      end

      def stand_root
        File.join(config[:kitchen_root], ".kitchen", "mn_fake", instance.name)
      end
    end
  end
end
