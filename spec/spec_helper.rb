# frozen_string_literal: true

require "fileutils"

# Keep every temporary file inside the repository (also for child kitchen processes).
ENV["TMPDIR"] = File.expand_path("../tmp/rspec", __dir__)
FileUtils.mkdir_p(ENV["TMPDIR"])

require "kitchen/multinode"

RSpec.configure do |config|
  config.example_status_persistence_file_path = ".rspec_status"
  config.disable_monkey_patching!
  config.expect_with(:rspec) { |c| c.syntax = :expect }
  config.order = :random
  Kernel.srand config.seed
end
