# Report: stage 5 — contract testing SDK

Date: 2026-12-28. Environment: Ruby 3.2.3, Bundler 4.0.10, test-kitchen 4.3.0, rspec 3.13.

## Done

| Area | Files |
|---|---|
| Static checks (plain Ruby) | `contract-testing/lib/kitchen/multinode/contract_testing/checks.rb` |
| RSpec shared examples | `contract_testing/rspec.rb`: `a kitchen-multinode plugin`, `a kitchen-multinode driver lifecycle` |
| In-process Kitchen project | `contract_testing/kitchen_project.rb` |
| Documentation | `contract-testing/README.md` |

Rules: common `api_version`, `mixin`, `capabilities`; driver `topology_validation`, `probe`, `lifecycle_methods`, `access`; transport `endpoint_validation`, `connection_for`; provisioner/verifier `requirements`. The live driver lifecycle covers create (valid, complete inventory matching the topology, no key material), YAML-safe state, idempotent destroy and rejection of an invalid topology.

## Commands run and results

| Command | Result |
|---|---|
| `bundle exec rake` (2 runs, random order) | isolation ok; unit 126, integration 17, contract 14 examples; 0 failures |
| `bundle exec rake build` | both gems built; SDK gem contains checks, rspec, kitchen_project |

## Acceptance checks

- **SDK detects intentionally broken plugins** (`contract-testing/spec/fixtures/broken/`): a driver with an unsupported API version, non-list `validate_topology`, invalid probe status, a declared but missing `snapshot_node`, a `reboot_node` with the wrong arity and a kind without endpoints; a transport with a non-list `validate_endpoint` and endpoint types without adapters or `connection_for`; a transport without capabilities; a provisioner without the mixin and with a capabilities file of another type. Checked directly (`checks_spec.rb`) and through the shared examples in a child `rspec` process (`shared_examples_spec.rb`): exactly the broken rules fail and the failure message lists the violations; conforming fake plugins pass every rule and the live lifecycle.
- **Independent project** (`external_project_spec.rb`): a project with its own Gemfile consumes both gems by `path:`, installs offline (`bundle install --local`) and runs the shared examples against the fake driver: 12 examples, 0 failures; `Gemfile.lock` resolves the SDK from its own path.

## Issues found and fixes

- `Array(violation)` turned a single `Violation` struct into its fields; replaced with explicit wrapping.
- The SDK spec run picked up `*_spec.rb` files of the independent project fixture; `contract-testing/.rspec` now excludes `spec/fixtures`.

## Not verified

- The independent project check in CI on GitHub (it relies on gems installed in `vendor/bundle`, the `ruby/setup-ruby` default).
- The live driver lifecycle examples against a real backend; they are exercised with the fake driver only.
- Ruby 3.1 and 3.3.

## Deviations from ADR

None.
