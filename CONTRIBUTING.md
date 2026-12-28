# Contributing

## Environment

```bash
bundle config set --local path vendor/bundle
bundle install
bundle exec rake
```

## Rules

- Everything committed to the repository (code, comments, documentation, commit messages) is written in English.
- Core must not depend on the SDK, RSpec, Salt, hypervisors or production plugins. `rake isolation` enforces this. Runtime dependencies are limited to `test-kitchen` and `json_schemer`.
- Do not fork or monkey-patch Test Kitchen without a reproducible blocker and an ADR change.
- Reuse the standard Kitchen lifecycle, state, locking, configuration, plugin loading, hooks and errors. Do not introduce a custom FSM, state store or scheduler.
- Errors inherit from `Kitchen::UserError` (configuration errors) or `Kitchen::ClientError` (plugin contract violations).
- Secrets appear in inventory only as references and never reach the logs.
- Changes to the public contract and schemas are documented in `docs/plugin-contract.md` and `CHANGELOG.md`; incompatible changes require a new API version.
- Tests are never reported as passing without actually running them.

## Commits

- Imperative mood: "Add topology validation", not "Added" or "Adds".
- Small, focused commits: one logical change per commit.
- Reference issues as `#NNNN` when applicable.
- No AI attribution lines.
- Rebase before push to keep history linear.

## Versioning

Core and the SDK are versioned in sync on the minor line (preliminary policy from ADR v3). The SDK declares a `~>` dependency on the compatible Core version.
