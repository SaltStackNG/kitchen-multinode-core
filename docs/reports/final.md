# Final report: kitchen-multinode-core MVP (stages 1-6)

Date: 2026-12-28. Environment: Ruby 3.2.3 (x86_64-linux), RubyGems 3.4.20, Bundler 4.0.10, test-kitchen 4.3.0, json_schemer 2.5.0, rspec 3.13. All commands ran locally; nothing was pushed and CI has not run on GitHub.

## Deliverables

| Deliverable | Location |
|---|---|
| Core gem `kitchen-multinode-core` 0.1.0.pre | `lib/`, `schemas/`, `kitchen-multinode-core.gemspec` |
| SDK gem `kitchen-multinode-contract-testing` 0.1.0.pre | `contract-testing/` |
| Tests | `spec/unit`, `spec/integration`, `contract-testing/spec` |
| CI | `.github/workflows/ci.yml` (Ruby 3.1-3.3, Test Kitchen 4.3.0) |
| Documentation | `README.md`, `docs/plugin-contract.md`, `docs/plugin-author-guide.md`, `contract-testing/README.md`, `examples/` |
| Stage reports | `docs/reports/stage-1.md` ... `stage-5.md` |

## Final verification (commands and results)

| Command | Result |
|---|---|
| `bundle exec rake` | isolation ok (Core loads without SDK and RSpec); unit 126 examples, 0 failures; integration 19 examples, 0 failures; contract 14 examples, 0 failures |
| `bundle exec rake build` | `pkg/kitchen-multinode-core-0.1.0.pre.gem`, `contract-testing/pkg/kitchen-multinode-contract-testing-0.1.0.pre.gem` |
| `gem install --local` of both gems into a clean `GEM_HOME` + `require` | Core 0.1.0.pre loaded with `RSpec` undefined (Kitchen 4.3.0); SDK loaded on top |
| `examples/two-node-fake`: `kitchen test -c 2` | `stand-fake` and `lifecycle-fake` finished, Test Kitchen finished without errors |

Every suite also passed repeated runs in random order during stages 2-5.

## Acceptance criteria (spec section 6)

| Criterion | Status | Evidence |
|---|---|---|
| Both gems build and install; Core loads without SDK and production plugins | met | `rake build`, clean `GEM_HOME` install, `rake isolation` (`script/check_isolation.rb`) |
| CI runs unit, integration and contract tests on Test Kitchen 4.3.0; other versions only after verification | partially: workflow written, **not run on GitHub** | `.github/workflows/ci.yml`; same tasks pass locally on Ruby 3.2 |
| Fake Native driver creates a two-node inventory; provisioner and verifier get separate connections; standard lifecycle without changing Kitchen | met | `spec/integration/prototype_lifecycle_spec.rb` (lifecycle, separate connections); `spec/unit/context_spec.rb` (one transport object per node) |
| Legacy scenario keeps single-node behaviour | met | integration "with a Legacy driver"; `context_spec.rb` "Legacy mode" |
| Incompatible API, missing required capability, invalid topology and endpoint rejected with diagnostics; pre-create errors create no resources | met | integration "errors detectable before create" (API version, empty topology, invalid node name, static and probed capabilities, transport without capabilities, incompatible endpoints); Legacy rejection at load; unit specs per component |
| Partial create, repeated destroy, connection cleanup on exceptions, instance isolation, no secret leakage in inventory and logs | met | integration partial create, verifier exception, parallel instances; `inventory_spec.rb` secrets; `endpoint_adapters_spec.rb`, `context_spec.rb` (secrets only in memory, masked close errors); `kitchen_internals_spec.rb` |
| Lifecycle API delegates supported operations and rejects unsupported ones | met | `spec/unit/lifecycle_api_spec.rb`; integration lifecycle scenarios |
| SDK detects an intentionally broken fake plugin | met | `contract-testing/spec/checks_spec.rb`, `shared_examples_spec.rb` |
| README: installation, test commands, MVP boundaries, integration example; documentation of public contracts and schema versions | met | `README.md`, `docs/plugin-contract.md`, `schemas/*.v1.json`, `examples/` |

## Deviations from ADR v3

1. **Legacy combinations are rejected at configuration load**, not in `create`. Kitchen offers no Ruby hook around `create` of an unmodified driver; the Native provisioner/verifier checks in `finalize_config!`. No resources are created, but one incompatible suite stops every command for the project; the error message explains cause, fix and this effect. Accepted during stage 4.
2. **Second runtime dependency `json_schemer`** for JSON Schema validation, by decision before stage 3.
3. **Dependency on a Kitchen internal:** per-node transports are built from the transport's `@provided_config` (no public accessor). Pinned by `spec/unit/kitchen_internals_spec.rb`. Not a fork.

## Reproducible blockers

None that require forking Test Kitchen.

## Findings about Test Kitchen 4.3.0 relevant to plugin authors

State is persisted after failed actions but has no in-action checkpoint; state is read with `YAML.safe_load`; plugin constructors mutate the config hash; `Ssh::Connection#inspect` exposes the password; SSH ignores the key when a password is set; `ActionFailed` details go only to the instance log; `ManagedVMLifecycle` is single-VM. Details and mitigations: `docs/plugin-author-guide.md`.

## Not verified / open

- CI on GitHub; Ruby 3.1 and 3.3; Test Kitchen versions other than 4.3.0.
- Real SSH connections and real backends (the adapters are verified up to Kitchen connection objects; drivers only with the fake backend). `winrm` and other transports are unknown to the Legacy registry.
- The design documents (Architecture v6, ADR v3, specification) are not in the repository: they disappeared from the working directory before the first commit and are written in Russian; repository content must be English.
- Gemspec `homepage`; version synchronization policy of Core and SDK is preliminary.
- Backlog, as in ADR v3: parallelism inside an instance, per-node `login`/`exec`, in-action checkpoints and SIGKILL recovery, pytest integration and external CLI/JSON-RPC (v2).
