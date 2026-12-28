# frozen_string_literal: true

module Kitchen
  module Multinode
    # Internal helpers.
    module Util
      module_function

      def deep_freeze(value)
        case value
        when Hash then value.to_h { |k, v| [deep_freeze(k), deep_freeze(v)] }.freeze
        when Array then value.map { |v| deep_freeze(v) }.freeze
        when String then value.frozen? ? value : value.dup.freeze
        else value.freeze
        end
      end
    end
  end
end
