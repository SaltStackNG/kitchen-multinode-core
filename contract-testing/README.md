# kitchen-multinode-contract-testing

Contract testing SDK for Native plugins of `kitchen-multinode-core`. Add it to the development/test group of a plugin; production Core does not depend on it.

```ruby
# Gemfile of a plugin
group :development, :test do
  gem "kitchen-multinode-contract-testing"
end
```

## RSpec

```ruby
require "kitchen/multinode/contract_testing/rspec"
require "kitchen/driver/example"

RSpec.describe Kitchen::Driver::Example do
  # Static contract: one example per rule of the plugin type.
  it_behaves_like "a kitchen-multinode plugin"

  # Live lifecycle (drivers only): uses real infrastructure through the driver.
  it_behaves_like "a kitchen-multinode driver lifecycle" do
    let(:kitchen_config) do
      {
        driver: { name: "example", topology: { nodes: { "node-a" => {}, "node-b" => {} } } },
        transport: { name: "ssh" },
        provisioner: { name: "dummy" },
        verifier: { name: "dummy" },
        platforms: [{ name: "debian-13" }],
        suites: [{ name: "contract" }],
      }
    end
  end
end

RSpec.describe Kitchen::Transport::Example do
  # Needed for endpoint types without a Core sample (Core provides ssh and local).
  let(:sample_endpoints) { { example_exec: { endpoint_schema: 1, target: "node-a" } } }

  it_behaves_like "a kitchen-multinode plugin"
end
```

Optional lets: `plugin_config` (constructor config, default `{}`), `sample_endpoints`. The plugin class can also be passed explicitly: `it_behaves_like "a kitchen-multinode plugin", Kitchen::Verifier::Example`.

## Rules

| Rule | Plugin types | Checks |
|---|---|---|
| `api_version` | all | declares `multinode_api_version` supported by the installed Core |
| `mixin` | all | inherits the Kitchen base class and includes the matching `Kitchen::Multinode::Mixins` module |
| `capabilities` | all | declares `multinode_capabilities_path`; the file exists, is valid `capabilities.v1` and has the right `plugin_type` |
| `topology_validation` | driver | `validate_topology` returns an Array of String problems for one- and two-node samples |
| `probe` | driver | `probe_capabilities` returns a Hash with `available`, `unavailable` or `unknown` for every `probe` capability |
| `lifecycle_methods` | driver | every lifecycle operation declared `true` or `probe` is implemented with the contract arity |
| `access` | driver | `default_kind` is a listed kind; every kind publishes at least one endpoint |
| `endpoint_validation` | transport | `validate_endpoint` returns an Array of String problems for a sample of every accepted type and version |
| `connection_for` | transport | without an own `connection_for`, every accepted endpoint type and version has a Core adapter |
| `requirements` | provisioner, verifier | `multinode_requirements` returns valid `Kitchen::Multinode::Requirements` |

The live driver lifecycle examples check that `create` stores a valid, complete inventory that matches the topology and contains no private key material, that state stays YAML-safe, that `destroy` is idempotent (also without a prior `create`) and that an invalid topology is rejected before any inventory is published.

## Plain Ruby

```ruby
require "kitchen/multinode/contract_testing"

checks = Kitchen::Multinode::ContractTesting::Checks.for(Kitchen::Driver::Example)
checks.violations.each { |v| puts v }   # "lifecycle_methods: declares lifecycle.snapshot but does not implement snapshot_node"
checks.valid?
```

`Kitchen::Multinode::ContractTesting::KitchenProject` builds real Kitchen instances in-process from a `kitchen.yml` hash, without reading the global Kitchen configuration.

## Versioning

The SDK requires the same Core minor line (`~> 0.1.0.pre`); synchronized versioning is a preliminary policy (ADR v3).
