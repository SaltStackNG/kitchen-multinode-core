# frozen_string_literal: true

require_relative "plugin"
require_relative "../endpoint_adapters"

module Kitchen
  module Multinode
    module Mixins
      # Native Transport contract.
      module Transport
        include Plugin

        def self.included(base)
          base.extend(Plugin::ClassMethods)
        end

        def multinode_plugin_type
          "transport"
        end

        # Backend-specific endpoint validation. Returns a list of problems (empty = valid).
        def validate_endpoint(_type, _endpoint)
          []
        end

        # Opens a connection to one node. Core calls it on a transport object dedicated to
        # that node, with an endpoint type the transport accepts. The default maps Core
        # endpoint types (ssh, local) to state keys; override it for custom endpoint types.
        # Never write resolved secrets into the given state.
        def connection_for(_node, type, endpoint, state)
          connection(state.merge(EndpointAdapters.state_for(type, endpoint)))
        end
      end
    end
  end
end
