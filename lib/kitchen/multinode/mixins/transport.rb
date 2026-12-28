# frozen_string_literal: true

require_relative "plugin"

module Kitchen
  module Multinode
    module Mixins
      # Native Transport contract. Connections per node (connection_for) arrive in stage 4.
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
      end
    end
  end
end
