# frozen_string_literal: true

# Acceptance check: Core loads without the SDK, RSpec and production plugins.
# Run without bundle exec, with -Ilib only, so nothing is loaded implicitly.
require "kitchen/multinode"

forbidden = %w[RSpec Kitchen::Multinode::ContractTesting]
leaked = forbidden.select { |name| Object.const_defined?(name) }
leaked += $LOADED_FEATURES.grep(%r{/(rspec|kitchen-multinode-contract-testing)[-/]})
abort("Core leaked test dependencies: #{leaked.uniq.join(', ')}") unless leaked.empty?

puts "core isolated: ok (Kitchen #{Kitchen::VERSION}, Core #{Kitchen::Multinode::VERSION})"
