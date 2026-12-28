# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versioning: SemVer.

## [Unreleased]

### Added

- Repository skeleton: `kitchen-multinode-core` gem and a separate `kitchen-multinode-contract-testing` gem.
- Plugin contract version `Kitchen::Multinode::API::VERSION = 1`.
- Error hierarchy built on `Kitchen::UserError` / `Kitchen::ClientError`.
- Rake tasks: isolation, unit/integration/contract specs, build; GitHub Actions CI.
