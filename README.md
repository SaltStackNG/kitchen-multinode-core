# kitchen-multinode-core

Optional multi-node extension for [Test Kitchen](https://kitchen.ci): one Kitchen instance is one isolated stand of one or more nodes.

Core defines versioned plugin contracts (Driver, Transport, Provisioner, Verifier), topology normalization, the inventory schema, capability matching and the node connection API. Core is independent of Salt, hypervisors and test frameworks, and does not fork Test Kitchen.

> Status: **pre-release 0.1.0.pre, MVP complete** (stages 1-6): see the [final report](docs/reports/final.md). Not yet published; CI has not run on GitHub yet. Design basis: Architecture v6, ADR v3 and the technical specification.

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

```yaml
driver:
  name: example            # a Native driver
  topology:
    controller: control
    defaults: { kind: vm, cpus: 2, memory: 2Gi }
    nodes:
      control: {}
      node-a: {}
      node-b: { platform: ubuntu-24.04 }
  requires:
    lifecycle: { snapshot: true }
transport:
  name: ssh                # standard Kitchen transport, one connection per node
provisioner:
  name: example            # reaches nodes by name through Kitchen::Multinode::Context
```

- [examples/two-node-fake](examples/two-node-fake/kitchen.yml): runnable without infrastructure (`kitchen test`).
- [examples/kubevirt-salt](examples/kubevirt-salt/kitchen.yml): target configuration for the future KubeVirt driver and Salt provisioner.

## Documentation

- [Plugin contract](docs/plugin-contract.md): API version, mixins, schemas, Context, connections, Legacy mode, Lifecycle API, errors.
- [Plugin author guide](docs/plugin-author-guide.md): step-by-step and pitfalls.
- [Contract testing SDK](contract-testing/README.md).
- [Reports](docs/reports/): per stage and final.

## License

Apache-2.0, see [LICENSE](LICENSE).
