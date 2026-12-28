# frozen_string_literal: true

module Kitchen
  module Multinode
    # Plugin contract version (multinode_api_version).
    # A Native plugin declares the version it implements; no declaration means Legacy.
    module API
      VERSION = 1
      SUPPORTED_VERSIONS = [1].freeze

      def self.supported?(version)
        SUPPORTED_VERSIONS.include?(version)
      end
    end
  end
end
