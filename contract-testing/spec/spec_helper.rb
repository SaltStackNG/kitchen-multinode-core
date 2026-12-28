# frozen_string_literal: true

require "kitchen/multinode/contract_testing"

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.order = :random
end
