# Report: stage 1 — skeleton

Date: 2026-12-28. Environment: Ruby 3.2.3 (x86_64-linux), RubyGems 3.4.20, Bundler 4.0.10, test-kitchen 4.3.0 (vendor/bundle).

## Done

- Directory layout per spec section 3. Files for later stages (`topology.rb`, `inventory.rb`, ...) are created in their own stages; no empty stubs were added.
- `kitchen-multinode-core.gemspec`: Ruby >= 3.1 (taken from `required_ruby_version` of test-kitchen 4.3.0), dependency `test-kitchen >= 4.3.0, < 5`, Apache-2.0 license.
- `contract-testing/kitchen-multinode-contract-testing.gemspec`: depends on Core `~> 0.1.0.pre` and `rspec ~> 3.13`.
- `Kitchen::Multinode::API` (contract version 1), error hierarchy on top of `Kitchen::UserError` / `Kitchen::ClientError`.
- Rake: `isolation`, `spec:unit`, `spec:integration`, `spec:contract`, `build:core`, `build:sdk`, `build`, `default`.
- README, CONTRIBUTING, CHANGELOG, `docs/plugin-contract.md` (draft), GitHub Actions CI.

## Commands run and results

| Command | Result |
|---|---|
| `bundle exec rake` | isolation ok; unit 6 examples, 0 failures; integration 0 examples; contract 1 example, 0 failures |
| `bundle exec rake build` | both gems built |
| `gem install --local` of both gems into a clean `GEM_HOME` (tmp/gemhome) + `require` | Core loads with `RSpec` undefined; SDK loads on top of Core |

## Issues found and fixes

- While resolving the Core Gemfile, Bundler evaluated the SDK gemspec, and its `require_relative` of the version file defined the SDK constant inside the Core process. The isolation check caught this. Fix: the SDK gemspec reads the version as text.
- RubyGems 3.4 rejects a directory in `gem build --output`; the full file path is passed instead.

## Not verified

- CI has not run on GitHub (the workflow was only checked to be valid YAML).
- Ruby 3.1 and 3.3 were not tested locally.
- `Gemfile.lock` is not committed so dependencies resolve per Ruby version in the matrix.

## Deviations from ADR

None.
