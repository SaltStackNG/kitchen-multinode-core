# frozen_string_literal: true

require "kitchen"
require "kitchen/multinode"

module Kitchen
  module Provisioner
    # Pretends to be Native without the mixin and ships a verifier capabilities file.
    class BrokenProvisioner < Kitchen::Provisioner::Base
      def self.multinode_api_version = 1

      def self.multinode_capabilities_path
        File.expand_path("../../../../../../spec/fixtures/prototype/plugins/kitchen/verifier/mn_fake_capabilities.yml", __dir__)
      end
    end
  end
end
