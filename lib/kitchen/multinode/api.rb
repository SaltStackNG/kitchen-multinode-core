# frozen_string_literal: true

require_relative "errors"

module Kitchen
  module Multinode
    # Plugin contract version (multinode_api_version).
    # A Native plugin declares the version it implements; no declaration means Legacy.
    module API
      VERSION = 1
      SUPPORTED_VERSIONS = [1].freeze

      module_function

      def supported?(version)
        SUPPORTED_VERSIONS.include?(version)
      end

      # :native when the plugin declares a contract version, :legacy otherwise.
      # Detection is automatic; there is no configuration switch.
      def mode(plugin)
        native?(plugin) ? :native : :legacy
      end

      def native?(plugin)
        plugin.respond_to?(:multinode_api_version) && !plugin.multinode_api_version.nil?
      end

      # Raises unless a Native plugin declares a version Core supports.
      def check!(plugin)
        version = plugin.multinode_api_version
        return true if supported?(version)

        raise IncompatibleAPIError,
          "#{plugin_label(plugin)} implements multinode API #{version.inspect}; " \
          "kitchen-multinode-core #{Multinode::VERSION} supports #{SUPPORTED_VERSIONS.inspect}"
      end

      # Fully qualified class name; anonymous classes fall back to #inspect.
      def plugin_label(plugin)
        plugin.class.name || plugin.class.inspect
      end
    end
  end
end
