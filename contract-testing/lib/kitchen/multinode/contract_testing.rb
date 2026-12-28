# frozen_string_literal: true

require "kitchen/multinode"
require_relative "contract_testing/version"

module Kitchen
  module Multinode
    # Contract testing SDK for Native plugins. For development and CI only;
    # production Core does not depend on it.
    module ContractTesting
    end
  end
end
