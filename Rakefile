# frozen_string_literal: true

require "rspec/core/rake_task"

ROOT = __dir__
SDK_DIR = File.join(ROOT, "contract-testing")

namespace :spec do
  RSpec::Core::RakeTask.new(:unit) { |t| t.pattern = "spec/unit/**/*_spec.rb" }
  RSpec::Core::RakeTask.new(:integration) { |t| t.pattern = "spec/integration/**/*_spec.rb" }

  desc "Run contract-testing SDK specs"
  task :contract do
    Dir.chdir(SDK_DIR) { sh "rspec --options .rspec spec" }
  end
end

desc "Verify that Core loads without SDK, RSpec and production plugins"
task :isolation do
  ruby "-Ilib script/check_isolation.rb"
end

namespace :build do
  desc "Build kitchen-multinode-core gem into pkg/"
  task :core do
    spec = Gem::Specification.load("kitchen-multinode-core.gemspec")
    mkdir_p "pkg"
    sh "gem build kitchen-multinode-core.gemspec --output pkg/#{spec.file_name}"
  end

  desc "Build kitchen-multinode-contract-testing gem into contract-testing/pkg/"
  task :sdk do
    Dir.chdir(SDK_DIR) do
      spec = Gem::Specification.load("kitchen-multinode-contract-testing.gemspec")
      mkdir_p "pkg"
      sh "gem build kitchen-multinode-contract-testing.gemspec --output pkg/#{spec.file_name}"
    end
  end
end

desc "Build both gems"
task build: %w[build:core build:sdk]

desc "Run all tests"
task spec: %w[spec:unit spec:integration spec:contract]

task default: %w[isolation spec]
