# frozen_string_literal: true

require "fileutils"

# Keep every temporary file inside the repository.
ENV["TMPDIR"] = File.expand_path("../../tmp/rspec", __dir__)
FileUtils.mkdir_p(ENV["TMPDIR"])

require "kitchen/multinode/contract_testing"

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.order = :random
end
