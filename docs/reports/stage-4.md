# Report: stage 4 — Context, connections, transport adapters, Legacy, Lifecycle API

Date: 2026-12-28. Environment: Ruby 3.2.3, Bundler 4.0.10, test-kitchen 4.3.0, json_schemer 2.5.0.

## Done

| Area | Files |
|---|---|
| Context facade | `lib/kitchen/multinode/context.rb` |
| Per-node connections | `connections.rb` |
| Endpoint adapters, secret references | `endpoint_adapters.rb`, `endpoint_adapters/{ssh,local}.rb`, `secret_ref.rb`, `schemas/endpoints/local.v1.json` |
| Legacy mode | `legacy.rb` |
| Lifecycle API | `lifecycle_api.rb` |
| Mixins | Transport `connection_for`; Provisioner/Verifier `multinode_context`, `with_multinode_connections`, Legacy check; Driver uses the Legacy transport registry |

The stage 2 prototype glue (`multinode_prototype.rb`) is removed: the fake plugins use only the Core API.

## Commands run and results

| Command | Result |
|---|---|
| `bundle exec rake` (2 runs, random order) | isolation ok; unit 126 examples, 0 failures; integration 17 examples, 0 failures; contract 1 example, 0 failures |
| `bundle exec rake build` | both gems built; Core gem contains the new files and the `local` endpoint schema |

## Scenarios covered

Integration (real `kitchen` CLI): provisioner reboots node-a and snapshots/restores node-b; the restore changes the node endpoint and the next connection follows it; an unconfirmed operation fails converge without touching nodes; Legacy driver with a two-node topology is rejected at configuration load; node transport override that accepts none of the driver endpoints is rejected before create.

Unit (real Kitchen objects built in-process with `Kitchen::Config`): one transport object and connection per node; cleanup on error and past individual close failures; nodes outside the inventory refused; invalid endpoint rejected by a Native transport; standard `ssh` transport through the adapter with key and password references, state unchanged; per-node transport of another type; Legacy single node; Lifecycle support, probe caching, delegation, refresh, ownership, contract violation, snapshot name validation; Legacy combination checks.

## Findings

1. **Kitchen `Ssh::Connection#inspect` exposes the password.** Any exception message that includes the connection object prints it (observed through a `NoMethodError`). Core never inspects connections and masks messages it logs on close; pinned by `spec/unit/kitchen_internals_spec.rb`. Recommendation: `key_ref` over `password_ref`.
2. **Kitchen SSH ignores `ssh_key` when a password is set** (`connection_options`). Documented.
3. **No Ruby lifecycle hook in Kitchen.** `LifecycleHooks` runs only local or remote shell commands, so Core cannot intercept `create` of an unmodified (Legacy) driver.

## Decision to review: Legacy rejection timing

The ADR requires rejecting incompatible Legacy combinations before resources are created. Without a fork, the only point before `create` for an unmodified driver is configuration load: the Native provisioner/verifier check runs in `finalize_config!`. This matches how Kitchen rejects other static configuration errors (unknown plugin, missing required config), but Kitchen loads all instances, so one incompatible suite blocks every command (including `kitchen list`) until fixed. Alternative: check in `converge` (resources already exist), which violates the ADR. Kept at configuration load.

## Process note

Specs used `Dir.mktmpdir` without a base directory, which writes under `/tmp`, outside the repository, during stage 3 and early stage 4 runs. `spec_helper` now sets `TMPDIR` to `tmp/rspec` inside the repository (inherited by child `kitchen` processes), and the one spec that did not remove its directory now uses the block form.

## Not verified

- Real SSH connections (no sshd available); the adapter is verified up to the Kitchen `Ssh::Connection` object, which connects lazily.
- `winrm` and other transports: not in the verified registry, so treated as unknown.
- Ruby 3.1 and 3.3; CI on GitHub.

## Deviations from ADR

None in behaviour. Legacy rejection happens at configuration load rather than at `create` (see above); resources are still never created.
