# frozen_string_literal: true

# Read the version as text instead of requiring it: otherwise Bundler, while
# resolving the Core Gemfile, defines the SDK constant inside the Core process.
version_file = File.expand_path("lib/kitchen/multinode/contract_testing/version.rb", __dir__)
sdk_version = File.read(version_file)[/VERSION = "([^"]+)"/, 1]

Gem::Specification.new do |spec|
  spec.name = "kitchen-multinode-contract-testing"
  spec.version = sdk_version
  spec.authors = ["Andru Cherny"]
  spec.summary = "Contract testing SDK for kitchen-multinode-core plugins"
  spec.description = "Shared RSpec contract suites for Native Driver, Transport, " \
                     "Provisioner and Verifier plugins of kitchen-multinode-core."
  spec.license = "Apache-2.0"
  spec.required_ruby_version = ">= 3.1"

  spec.files = Dir["lib/**/*.rb", "LICENSE", "README.md"]
  spec.require_paths = ["lib"]

  # Preliminary version sync policy (ADR v3): the SDK requires the same Core minor line.
  spec.add_dependency "kitchen-multinode-core", "~> 0.1.0.pre"
  spec.add_dependency "rspec", "~> 3.13"
end
