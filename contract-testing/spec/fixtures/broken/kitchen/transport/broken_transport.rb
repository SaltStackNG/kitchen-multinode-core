# frozen_string_literal: true

require "kitchen"
require "kitchen/multinode"

module Kitchen
  module Transport
    # Intentionally violates the transport contract.
    class BrokenTransport < Kitchen::Transport::Base
      include Kitchen::Multinode::Mixins::Transport

      multinode_api_version 1
      multinode_capabilities_path File.expand_path("broken_transport_capabilities.yml", __dir__)

      # Must return an Array of String problems.
      def validate_endpoint(_type, _endpoint)
        nil
      end
      # Accepts telnet and ssh v3 without connection_for and without Core adapters.
    end

    # Declares no capabilities at all.
    class BrokenTransportNoCapabilities < Kitchen::Transport::Base
      include Kitchen::Multinode::Mixins::Transport

      multinode_api_version 1
    end
  end
end
