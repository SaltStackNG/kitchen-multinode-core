# Report: stage 3 — contracts, schemas, topology, inventory, capabilities

Date: 2026-12-28. Environment: Ruby 3.2.3, Bundler 4.0.10, test-kitchen 4.3.0, json_schemer 2.5.0.

## Decisions taken before the stage

1. Schemas are JSON Schema (draft 2020-12) validated with `json_schemer`, a second runtime dependency of Core.
2. A Native plugin declares the location of its `capabilities.yml` with the class method `multinode_capabilities_path`.
3. Inventory export is `Inventory#to_json` only; no file is written (file export is deferred to v2 with pytest).

## Done

| Area | Files |
|---|---|
| Schemas | `schemas/{topology,requirements,capabilities,inventory}.v1.json`, `schemas/endpoints/ssh.v1.json` |
| Schema validation | `lib/kitchen/multinode/schema.rb` |
| Plugin contract | `api.rb` (Native/Legacy detection, version check), `mixins/{plugin,driver,transport,provisioner,verifier}.rb` |
| Topology | `topology.rb` |
| Requirements and capabilities | `requirements.rb`, `capabilities.rb` (including `Capabilities::Matcher`) |
| Inventory | `inventory.rb` |
| Documentation | `docs/plugin-contract.md` |

The stage 2 fake plugins now use the Core mixins and ship `capabilities.yml`; only per-node connections remain prototype glue until stage 4.

## Commands run and results

| Command | Result |
|---|---|
| `bundle exec rake` | isolation ok; unit 90 examples, 0 failures; integration 13 examples, 0 failures; contract 1 example, 0 failures |
| `bundle exec rake spec:integration` (2 more runs, random order) | 13 examples, 0 failures each |
| `bundle exec rake build` + `gem install --local` into a clean `GEM_HOME` | gem contains `schemas/` and mixins; installed Core validates a topology using its bundled schemas; RSpec not loaded |
| All schemas against the JSON Schema metaschema | valid |

## New integration scenarios (real `kitchen` CLI)

- Required capability statically unavailable → rejected before create.
- Required `probe` capability reported `unknown` → rejected before create; reported `available` → stand created.
- Node transport override without capabilities (`exec`) → rejected before create.
- Inventory stored in state is a valid `inventory.v1` document; resource IDs are in a driver-private key.

## Issues found and fixes

- Ruby 3 passes a braceless hash with string keys as keyword arguments; `Inventory.build` called `from_h` that way and raised `ArgumentError`. Fixed with explicit braces.
- `json_schemer` reports `propertyNames` errors against the resolved `$ref`, without naming the key. `Schema.errors` now detects property-name errors from the data and names the key (keys are structure, not values, so this does not leak secrets).
- The generic secret rule produced "matches `not` schema"; inventory errors now add a hint about `*_ref` references.

## Not verified

- Ruby 3.1 and 3.3, CI on GitHub.
- Standard Kitchen transports (`ssh`, `exec`, `winrm`) publish no capabilities, so a Native driver combined with them is rejected as "compatibility is unknown". The registry of verified Legacy transport capabilities and endpoint adapters is stage 4 work.
- Requirements of Native provisioners/verifiers combined with a Legacy driver are not checked yet (Legacy adapter, stage 4).

## Deviations from ADR

None. Note: Core now has two runtime dependencies (`test-kitchen`, `json_schemer`), by decision 1 above.
