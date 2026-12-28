# Report: stage 2 — prototype on Test Kitchen 4.3.0

Date: 2026-12-28. Environment: Ruby 3.2.3, Bundler 4.0.10, test-kitchen 4.3.0 (unmodified, from rubygems.org).

## Goal

Confirm that multi-node instances work on unmodified Test Kitchen 4.3.0 with fake plugins: standard lifecycle, standard state, several nodes, no fork.

## Result

Feasible without a fork or monkey patches. All scenarios run through the real `kitchen` CLI in a subprocess.

## Prototype

Test-only code in `spec/fixtures/prototype/plugins/` (not part of the gem):

| File | Role |
|---|---|
| `kitchen/multinode_prototype.rb` | Prototype Core glue: Native/Legacy detection, API version check, topology normalization, endpoint adapters, per-node connections |
| `kitchen/driver/mn_fake.rb` | Native driver (`multinode_api_version`); each node is a directory under `.kitchen/mn_fake/<instance>/` |
| `kitchen/transport/mn_local.rb` | Transport executing commands inside a node directory; logs every connection open/close |
| `kitchen/provisioner/mn_fake.rb` | Writes a marker on every node through its own connection |
| `kitchen/verifier/mn_fake.rb` | Checks the marker on every node |

## Commands run and results

| Command | Result |
|---|---|
| `bundle exec rake spec:integration` (3 runs, random order) | 9 examples, 0 failures each run |
| `bundle exec rake` | isolation ok; unit 9 examples, 0 failures; integration 9 examples, 0 failures; contract 1 example, 0 failures |

## Scenarios covered (`spec/integration/prototype_lifecycle_spec.rb`)

| Scenario | Outcome |
|---|---|
| `create`, `converge`, `verify`, `destroy` with two nodes | Inventory of both nodes stored in Kitchen state under `multinode`; state file and resources removed after destroy |
| Separate connections | `kitchen test`: 4 distinct connections (2 nodes x converge/verify), all closed |
| Partial create | Failure on node-b keeps node-a resource ID in state; destroy removes it; second destroy succeeds |
| Exception in verifier | Instance fails; every opened connection is closed |
| Unsupported API version, empty topology, invalid node name | Rejected in `create` before any resource is created, diagnostic in CLI output |
| Legacy driver (`dummy` + `exec`) | Detected automatically; single node `default`; standard behaviour |
| Two instances with `-c 2` | Separate state and stands; destroying one leaves the other intact |

## Findings (input for stages 3-4)

1. **State persistence on failure.** `ActionRunner` writes state in `ensure`, so resource IDs recorded during `create` survive a failed action. This covers partial create without a custom store.
2. **State format.** State is written with `YAML.dump` of stringified keys and read with `YAML.safe_load`, then keys are symbolized recursively. Inventory values must be plain strings, numbers, booleans, arrays and hashes; symbols as values are not allowed.
3. **No mid-action checkpoint for regular drivers.** `StateFile#write_atomically` is used only by `ManagedVMLifecycle`; the instance's state file is private. A SIGKILL during `create` loses IDs recorded in that action. Already in the ADR backlog.
4. **Per-node transport objects are required.** The SSH transport caches one connection and calls `cleanup!` whenever connection options change, so one transport object cannot serve several nodes without reconnecting. The prototype builds one transport object per node.
5. **Internal dependency: `@provided_config`.** Kitchen has no public accessor for a plugin's original configuration. The prototype reads `@provided_config` to clone the transport. Pinned by `spec/unit/kitchen_internals_spec.rb`. Alternative for stage 4: build per-node transport config from the Kitchen configuration data rather than from the plugin object.
6. **Kitchen mutates constructor config.** `Configurable#init_config` writes defaults into the hash it receives. Core must pass a copy when building plugins (pinned by a spec).
7. **Where to validate before create.** Validation in `finalize_config!` would break every command, including `kitchen list`. The prototype validates at the start of `Driver#create`, the earliest action-scoped point; capability probes need infrastructure access and belong there too.
8. **Error reporting.** `Kitchen::UserError` raised in a driver appears in CLI output; `ActionFailed` details go to `.kitchen/logs/<instance>.log`, as for any Kitchen plugin.
9. **ManagedVMLifecycle (new in 4.3.0) is single-VM.** It owns the `managed_vm` state key and cannot represent a multi-node stand. Core must not use that key.
10. **`Driver#with_instance_lifecycle`** wraps the whole transition and is a standard place for an instance-level lock if one is needed.
11. **Verifier aggregation.** The fake verifier stops at the first failed node. The real Verifier contract should define whether all nodes are checked before failing.

## Not verified

- SSH and other standard transports with real endpoints (no sshd in this environment); only the endpoint adapter mechanism was exercised.
- Ruby 3.1 and 3.3; CI on GitHub.
- Kitchen versions other than 4.3.0.

## Deviations from ADR

None. Finding 5 is a dependency on a Kitchen internal, not a fork; it is pinned by a test and listed for review in stage 4.
