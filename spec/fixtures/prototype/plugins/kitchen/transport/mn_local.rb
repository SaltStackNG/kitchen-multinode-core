# frozen_string_literal: true

require "fileutils"
require "open3"
require "kitchen"
require "kitchen/multinode"

module Kitchen
  module Transport
    # Fake Native transport: a node is a local directory published as a local_dir endpoint.
    # Every connection open and close is appended to <kitchen_root>/.kitchen/mn_local.log.
    class MnLocal < Kitchen::Transport::Base
      include Kitchen::Multinode::Mixins::Transport

      kitchen_transport_api_version 1
      multinode_api_version 1
      multinode_capabilities_path File.expand_path("mn_local_capabilities.yml", __dir__)

      def validate_endpoint(type, endpoint)
        return [] unless type == "local_dir"

        path = endpoint["path"]
        path.is_a?(String) && path.start_with?("/") ? [] : ["path must be an absolute directory path"]
      end

      # Custom endpoint type, so Core's default adapters do not apply.
      def connection_for(_node, _type, endpoint, _state, &block)
        log = File.join(config[:kitchen_root], ".kitchen", "mn_local.log")
        Connection.new(root: endpoint.fetch("path"), log:, logger:, &block)
      end

      def connection(_state)
        raise ClientError, "mn_local connects only through kitchen-multinode-core (connection_for)"
      end

      class Connection < Kitchen::Transport::Base::Connection
        def initialize(options = {})
          super
          record("open")
        end

        def execute(command)
          output, status = Open3.capture2e("sh", "-c", command, chdir: options[:root])
          return output if status.success?

          raise TransportFailed.new("command failed on #{options[:root]}: #{output}", status.exitstatus)
        end

        def upload(locals, remote)
          target = File.join(options[:root], remote)
          FileUtils.mkdir_p(target)
          Array(locals).each { |local| FileUtils.cp_r(local, target) }
        end

        # Prints the node directory, so specs can see which node `kitchen login` opened.
        def login_command
          LoginCommand.new("pwd", [], chdir: options[:root])
        end

        def download(remotes, local)
          FileUtils.mkdir_p(local)
          Array(remotes).each { |remote| FileUtils.cp_r(File.join(options[:root], remote), local) }
        end

        def close
          return if @closed

          @closed = true
          record("close")
        end

        private

        def record(event)
          File.open(options[:log], "a") { |f| f.puts("#{event} #{object_id} #{options[:root]}") }
        end
      end
    end
  end
end
