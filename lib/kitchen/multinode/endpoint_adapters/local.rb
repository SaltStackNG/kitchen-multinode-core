# frozen_string_literal: true

module Kitchen
  module Multinode
    module EndpointAdapters
      # local v1: the node is the Kitchen runner itself; no connection data is needed.
      module Local
        module_function

        def to_state(_endpoint)
          {}
        end
      end
    end
  end
end
