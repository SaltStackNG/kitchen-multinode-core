# frozen_string_literal: true

require "kitchen/multinode"
require_relative "contract_testing/version"
require_relative "contract_testing/checks"
require_relative "contract_testing/kitchen_project"

module Kitchen
  module Multinode
    # Contract testing SDK for Native plugins. For development and CI only;
    # production Core does not depend on it.
    #
    #   Kitchen::Multinode::ContractTesting::Checks.for(MyDriver).violations   # plain Ruby
    #   require "kitchen/multinode/contract_testing/rspec"                     # RSpec shared examples
    module ContractTesting
    end
  end
end
