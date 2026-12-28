# frozen_string_literal: true

source "https://rubygems.org"

gemspec

# Pin the Test Kitchen version for the CI matrix: KITCHEN_VERSION=4.3.0
gem "test-kitchen", ENV.fetch("KITCHEN_VERSION", "4.3.0")

gem "kitchen-multinode-contract-testing", path: "contract-testing"

group :development do
  gem "rake", "~> 13.0"
  gem "rspec", "~> 3.13"
end
