# frozen_string_literal: true

require "kitchen"
require "kitchen/multinode"

module Kitchen
  module Driver
    # Intentionally violates the driver contract; every rule except mixin must fail.
    class BrokenDriver < Kitchen::Driver::Base
      include Kitchen::Multinode::Mixins::Driver

      multinode_api_version 2
      multinode_capabilities_path File.expand_path("broken_driver_capabilities.yml", __dir__)

      def validate_topology(_topology)
        "looks fine"
      end

      def probe_capabilities(paths)
        paths.to_h { |path| [path, "maybe"] }
      end

      # lifecycle.reboot is declared, but the node argument is missing.
      def reboot_node(state); end
      # lifecycle.snapshot is declared, but snapshot_node is not implemented.
    end
  end
end
