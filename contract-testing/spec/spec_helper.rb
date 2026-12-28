# frozen_string_literal: true

require "fileutils"

REPO_ROOT = File.expand_path("../..", __dir__)
GOOD_PLUGINS = File.join(REPO_ROOT, "spec/fixtures/prototype/plugins")
BROKEN_PLUGINS = File.join(__dir__, "fixtures/broken")

# Keep every temporary file inside the repository (also for child processes).
ENV["TMPDIR"] = File.join(REPO_ROOT, "tmp/rspec")
FileUtils.mkdir_p(ENV["TMPDIR"])

[GOOD_PLUGINS, BROKEN_PLUGINS].each { |path| $LOAD_PATH.unshift(path) unless $LOAD_PATH.include?(path) }

require "kitchen/multinode/contract_testing"

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.order = :random
end
