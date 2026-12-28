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
