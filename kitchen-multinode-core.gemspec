# frozen_string_literal: true

require_relative "lib/kitchen/multinode/version"

Gem::Specification.new do |spec|
  spec.name = "kitchen-multinode-core"
  spec.version = Kitchen::Multinode::VERSION
  spec.authors = ["Andru Cherny"]
  spec.summary = "Optional multi-node extension core for Test Kitchen"
  spec.description = "Versioned plugin contracts, topology, inventory, capabilities and " \
                     "connection API for multi-node Test Kitchen instances. " \
                     "Independent of Salt, hypervisors and test frameworks."
  spec.license = "Apache-2.0"
  spec.required_ruby_version = ">= 3.1"

  spec.files = Dir["lib/**/*.rb", "schemas/**/*", "LICENSE", "README.md", "CHANGELOG.md"]
  spec.require_paths = ["lib"]

  spec.add_dependency "json_schemer", "~> 2.4"
  spec.add_dependency "test-kitchen", ">= 4.3.0", "< 5"
end
