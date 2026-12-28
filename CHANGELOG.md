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
