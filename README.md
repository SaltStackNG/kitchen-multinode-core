# kitchen-multinode-core

Optional multi-node extension for [Test Kitchen](https://kitchen.ci): one Kitchen instance is one isolated stand of one or more nodes.

Core defines versioned plugin contracts (Driver, Transport, Provisioner, Verifier), topology normalization, the inventory schema, capability matching and the node connection API. Core is independent of Salt, hypervisors and test frameworks, and does not fork Test Kitchen.

> Status: **pre-release, stage 5 of 6**: plugin contract, schemas, topology, capabilities, inventory, Context, connections, Legacy mode, Lifecycle API and the contract testing SDK are implemented ([plugin contract](docs/plugin-contract.md), [contract testing](contract-testing/README.md), [stage 5 report](docs/reports/stage-5.md)). Example and plugin author guide come in stage 6. Design basis: Architecture v6, ADR v3 and the technical specification.

## Repository layout

| Gem | Directory | Purpose |
|---|---|---|
| `kitchen-multinode-core` | `/` | Production Core. Depends on `test-kitchen` and `json_schemer` only. |
| `kitchen-multinode-contract-testing` | `contract-testing/` | Contract testing SDK for plugin authors (RSpec). Development and CI only. |

## Requirements

- Ruby >= 3.1 (matches `required_ruby_version` of test-kitchen 4.3.0).
- Test Kitchen >= 4.3.0, < 5. 3.x is out of MVP scope. Other 4.x versions are declared supported only after they pass CI.

## Installation

The gems are not published yet. Build from source:

```bash
bundle config set --local path vendor/bundle
bundle install
bundle exec rake build
gem install pkg/kitchen-multinode-core-*.gem
gem install contract-testing/pkg/kitchen-multinode-contract-testing-*.gem   # plugin development only
```

## Testing

```bash
bundle exec rake                  # isolation check + all specs
bundle exec rake isolation        # Core loads without the SDK and RSpec
bundle exec rake spec:unit
bundle exec rake spec:integration
bundle exec rake spec:contract    # SDK specs
bundle exec rake build            # build both gems
KITCHEN_VERSION=4.3.0 bundle update test-kitchen && bundle exec rake  # another Kitchen version
```

## MVP scope (v1)

In scope: plugin contracts, topology, capabilities, inventory, connections, Context, Lifecycle API, Legacy mode, Contract SDK. Standard Kitchen lifecycle, state, locking and instance concurrency are reused.

Out of scope (v2): pytest integration, external CLI, JSON-RPC. Separate repositories: KubeVirt Native driver, Salt Provisioner, multi-node verifier.

## Integration example

Will be added in stage 6 (`examples/`).

## License

Apache-2.0, see [LICENSE](LICENSE).
