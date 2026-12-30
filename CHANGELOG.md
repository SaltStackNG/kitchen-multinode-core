# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versioning: SemVer.

## [Unreleased]

### Added

- Repository skeleton: `kitchen-multinode-core` gem and a separate `kitchen-multinode-contract-testing` gem.
- Plugin contract version `Kitchen::Multinode::API::VERSION = 1`.
- Error hierarchy built on `Kitchen::UserError` / `Kitchen::ClientError`.
- Rake tasks: isolation, unit/integration/contract specs, build; GitHub Actions CI.
- Stage 2 prototype: fake Native/Legacy plugins and integration specs running the real `kitchen` CLI on Test Kitchen 4.3.0.
- Specs pinning Test Kitchen internals Core relies on.
- JSON Schemas v1 for topology, requirements, capabilities, inventory and the ssh endpoint; validation with `json_schemer` (new runtime dependency).
- Plugin contract mixins for Driver, Transport, Provisioner and Verifier with `multinode_api_version` and `multinode_capabilities_path` declarations; automatic Native/Legacy detection.
- `Topology` normalization with defaults, per-node overrides and instance platform inheritance.
- `Requirements` and `Capabilities` with a matcher that probes `probe` capabilities at runtime and rejects unavailable or unknown requirements before create.
- `Inventory` stored in Kitchen state, secret references enforced, derived JSON export.
- `Context` facade and `Connections`: one transport object and connection per node, per-node transport overrides, guaranteed cleanup.
- Endpoint adapters for `ssh` v1 and `local` v1, secret references (`env:`, `file:`), `local` v1 endpoint schema.
- Legacy mode: single `default` node, verified capabilities of the standard `ssh` and `exec` transports, rejection of incompatible combinations at configuration load.
- `LifecycleAPI`: reboot, stop, start, snapshot and restore delegated to the driver when confirmed, with inventory and connection refresh.
- Contract testing SDK: static contract checks per plugin type, RSpec shared examples (`a kitchen-multinode plugin`, `a kitchen-multinode driver lifecycle`) and an in-process `KitchenProject` helper.
- Examples (`examples/two-node-fake`, `examples/kubevirt-salt`) and a plugin author guide.
- `kitchen exec` and `kitchen login` on Native instances: routed to the nodes through `Context` (`KITCHEN_NODE` selects nodes; `exec` runs on every node and reports all failures, `login` opens the controller by default).
- `multinode` verifier: runs a standard verifier (for example kitchen-inspec) once per node with the node's endpoint in a copy of the state, per-node settings and `%{node}`, aggregated failures; never passes passwords. kitchen-inspec limitations documented in the plugin contract.
