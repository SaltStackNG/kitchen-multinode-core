# frozen_string_literal: true

require_relative "errors"
require_relative "endpoint_adapters/local"
require_relative "endpoint_adapters/ssh"

module Kitchen
  module Multinode
    # Adapters translate a typed inventory endpoint into the state keys a standard
    # Kitchen transport reads in #connection(state). The result is merged into a copy of
    # the instance state, so resolved secrets never reach the state file.
    module EndpointAdapters
      REGISTRY = {
        "local" => { 1 => Local },
        "ssh" => { 1 => Ssh },
      }.freeze

      module_function

      def fetch(type, version)
        REGISTRY.dig(type.to_s, version) or
          raise EndpointError, "no endpoint adapter for #{type} v#{version}"
      end

      def state_for(type, endpoint)
        fetch(type, endpoint.fetch("endpoint_schema")).to_state(endpoint)
      end
    end
  end
end
