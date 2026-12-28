# Plugin Contract, API version 1

Status: **draft for v1**. Contract version, mixins, schemas, topology, capabilities and inventory are implemented (stage 3). Connections, Context, Legacy adapter and Lifecycle API follow in stage 4; signatures marked *stage 4* may still change.

## Native and Legacy

A plugin is **Native** when it declares a contract version; otherwise it is **Legacy**. Detection is automatic (`Kitchen::Multinode::API.mode(plugin)`), with no configuration switch.

```ruby
class Kitchen::Driver::Example < Kitchen::Driver::Base
  include Kitchen::Multinode::Mixins::Driver

  multinode_api_version 1
  multinode_capabilities_path File.expand_path("capabilities.yml", __dir__)
end
```

- Supported versions: `Kitchen::Multinode::API::SUPPORTED_VERSIONS` (currently `[1]`). Another version raises `IncompatibleAPIError` before any resource is created.
- `multinode_capabilities_path` is mandatory for Native plugins; the file ships in the plugin gem.
- Declarations are inherited by subclasses and can be overridden.

## Mixins

| Mixin | Plugin hooks (override as needed) | Provided by Core |
|---|---|---|
| `Mixins::Driver` | `validate_topology(topology) -> [String]`, `probe_capabilities(paths) -> {path => status}` | `default_config :topology`, `default_config :requires`, `multinode_topology`, `multinode_preflight!`, `multinode_inventory(state)` |
| `Mixins::Transport` | `validate_endpoint(type, endpoint) -> [String]`; `connection_for` *stage 4* | — |
| `Mixins::Provisioner` | `multinode_requirements -> Requirements` (default: `requires` from capabilities.yml) | — |
| `Mixins::Verifier` | same as Provisioner | — |

All mixins provide `multinode_api_version` and `multinode_capabilities` (loaded and validated once per plugin object).

### Driver flow

```ruby
def create(state)
  topology = multinode_preflight!          # before any resource exists
  topology.nodes.each do |node|
    # create the resource, record its ID in a driver-private state key at once
    Kitchen::Multinode::Inventory.build(instance: instance.name, nodes: published).store(state)
  end
end
```

`multinode_preflight!`, in order:

1. Checks the contract version of the driver and of Native provisioner/verifier.
2. Normalizes `config[:topology]` (`Topology.normalize`) and runs `validate_topology`.
3. Collects requirements: derived from the topology, `driver.requires`, Native provisioner and verifier.
4. Matches them against the driver capabilities, calling `probe_capabilities` once for capabilities declared as `probe`.
5. Checks per node that the selected transport accepts an endpoint type and schema version the driver offers for the node kind, and supports the required operations.

Every problem is reported in one error. There is no fallback and no silent skip.

Validation runs in `create`, not in `finalize_config!`, so `kitchen list` and other commands keep working with an invalid suite.

## Topology (`schemas/topology.v1.json`)

```yaml
driver:
  topology:
    controller: control            # optional, must be a declared node
    defaults: { kind: vm, cpus: 2, memory: 2Gi }
    nodes:
      control: { kind: system_container }
      node-a: { cpus: 4 }
      node-b: { platform: ubuntu-24.04, transport: { name: kubernetes_exec } }
      node-c:                      # no settings: defaults only, driver may choose the kind
  requires:
    lifecycle: { snapshot: true }
```

- Node names: DNS labels (`a-z`, `0-9`, `-`, up to 63 characters).
- `kind`: identifier; if set it is a strict requirement, otherwise the driver uses its `default_kind`.
- `memory`: integer with a binary unit (`Ki`, `Mi`, `Gi`, `Ti`).
- `platform` defaults to the instance platform. `transport` overrides the instance transport for one node.
- `options`: backend-specific settings, validated by the driver.
- Inheritance: Kitchen deep-merges the common, platform and suite `driver` blocks first; then `defaults` applies to every node and the node's own settings win. A suite can add or change nodes but cannot remove inherited ones.
- A Native driver without a topology gets one node named `default`.

`Topology` is immutable: `nodes`, `[]`, `fetch`, `node_names`, `controller`, `multi_node?`, `platforms`, `kinds`; `Node#memory_bytes`, `#transport_name`.

## Capabilities (`schemas/capabilities.v1.json`)

Flags are `true`, `false` or `probe` (implemented, but availability depends on the infrastructure and must be confirmed at runtime).

```yaml
# driver
schema_version: 1
plugin_type: driver
compute: { kinds: [vm, system_container], default_kind: vm, mixed: true }
topology: { single_node: true, multi_node: true, mixed_platforms: true }
network: { isolation: true }
lifecycle: { reboot: true, snapshot: probe }
storage: { additional_disks: false }
access:
  vm: { ssh: [1] }
  system_container: { ssh: [1], lxc_exec: [1] }
---
# transport
schema_version: 1
plugin_type: transport
accepts: { ssh: [1] }
operations: [execute, upload, download]
---
# provisioner or verifier
schema_version: 1
plugin_type: provisioner
requires:
  operations: [execute, upload]
```

Probe results: `available`, `unavailable`, `unknown`. A missing result counts as `unknown`; any other value is a `ContractViolation`.

## Requirements (`schemas/requirements.v1.json`)

Same sections as driver capabilities plus `operations`. A flag must be `true`; every list member is required. Derived automatically from the topology: `topology.single_node` or `topology.multi_node`, `topology.mixed_platforms`, `compute.kinds[...]`, `compute.mixed`.

## Inventory (`schemas/inventory.v1.json`)

```yaml
schema_version: 1
instance: distributed-debian-13
nodes:
  node-a:
    kind: vm
    platform: debian-13
    internal_address: 10.10.0.11
    access:
      ssh: { endpoint_schema: 1, host: 192.0.2.10, port: 2222, user: kitchen, key_ref: /run/kitchen/key }
```

- Stored in Kitchen state under `multinode`; Kitchen persists it, including after a failed action. `Inventory#to_json` is a derived export.
- Endpoint values are scalars. Keys named like a secret (`password`, `token`, `secret`, `passphrase`, `credentials`, `private_key`, `key`, or ending in `_password`, `_key`, ...) are rejected; secrets are `*_ref` references. Private key material is rejected in any field. Error messages never echo values.
- Endpoint types with a Core schema are validated against it: `ssh` v1 (`schemas/endpoints/ssh.v1.json`).
- Resource IDs for cleanup are driver-private and live in a driver-specific state key. Do not use the `multinode` or `managed_vm` keys for them.
- `missing_nodes(topology)` / `complete?(topology)` support partial create; `validate_against!(topology)` checks declared nodes, kind and platform.

## Errors

| Class | Kitchen base | When |
|---|---|---|
| `ConfigurationError`, `TopologyError`, `CapabilityError`, `IncompatibleAPIError`, `EndpointError` | `Kitchen::UserError` | Before create; configuration or environment |
| `ContractViolation`, `InventoryError` | `Kitchen::ClientError` | A plugin violated the contract |

## Versioning

Schemas carry `$id` `urn:kitchen-multinode:schema:<name>:v<N>` and `schema_version`. Incompatible changes require a new schema version and, for plugin-facing changes, a new API version.
