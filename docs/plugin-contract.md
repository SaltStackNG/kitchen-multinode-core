# Plugin Contract, API version 1

Status: **draft for v1**. Implemented: contract version, mixins, schemas, topology, capabilities, inventory (stage 3); Context, connections, endpoint adapters, Legacy mode and Lifecycle API (stage 4). Signatures may still change before 1.0.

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
| `Mixins::Transport` | `validate_endpoint(type, endpoint) -> [String]`, `connection_for(node, type, endpoint, state) -> Connection` | default `connection_for` through Core endpoint adapters |
| `Mixins::Provisioner` | `multinode_requirements -> Requirements` (default: `requires` from capabilities.yml) | `multinode_context(state)`, `with_multinode_connections(state) { \|nodes\| }`, Legacy check in `finalize_config!` |
| `Mixins::Verifier` | same as Provisioner | same as Provisioner |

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

## Context and connections

Provisioners and verifiers reach nodes through `Kitchen::Multinode::Context`, a thin facade over the instance and the state hash of the running action. It has no lifecycle or store of its own.

```ruby
def call(state)
  context = multinode_context(state)
  context.with_connections do |nodes|          # all connections closed afterwards, also on error
    nodes.each { |name, conn| conn.execute("hostname") }
    nodes.fetch("node-a").upload("files", "/tmp/kitchen")
  end
end
```

| Method | Result |
|---|---|
| `mode` | `:native` or `:legacy` (from the driver) |
| `topology`, `inventory`, `node_names` | normalized topology; inventory from state (nil in Legacy); logical node names |
| `connections` / `connection(node)` | `Connections` (`fetch`, `[]`, `each`, `reset(node = nil)`, `close`); a node connection |
| `with_connections { \|nodes\| }` | yields `Connections`, closes everything afterwards |
| `lifecycle` | `LifecycleAPI` |
| `refresh!` | re-read the inventory after the driver changed it |

Connection objects are standard Kitchen transport connections: `execute`, `upload`, `download`, `close`.

- Every node gets its **own transport object** (built from the instance transport configuration, or from the node's `transport` override in the topology) and its own connection, opened lazily and cached per node.
- Only nodes in the inventory of the current instance are reachable.
- The endpoint is the first type, in the transport's `accepts` order, that the node offers with an accepted `endpoint_schema`. No match is an `EndpointError`; there is no fallback to another transport.
- Native transports get `validate_endpoint` and then `connection_for`. Standard transports get `connection(state)` with the endpoint mapped by an adapter.
- Closing continues past individual failures and logs them with Kitchen's password masking.

### Endpoint adapters and secret references

| Endpoint | Transport state | Notes |
|---|---|---|
| `ssh` v1 | `hostname`, `port`, `username`, `ssh_key` (from `key_ref`), `password` (from `password_ref`) | Kitchen ignores `ssh_key` when a password is set |
| `local` v1 | none | node is the Kitchen runner (exec transport) |

References: `env:NAME`, `file:/path` or `/path`. `key_ref` must be a file. Resolved values are merged into a copy of the state for the transport call only; they are never written to the state file.

Security note: `Kitchen::Transport::Ssh::Connection#inspect` (Test Kitchen 4.3.0) includes the password. Core never inspects or logs connection objects; plugins must not either. Prefer `key_ref` over `password_ref`.

## Legacy mode

- A Legacy driver provides one node, `default`, reached through the instance transport with standard Kitchen state. No inventory, no lifecycle operations.
- Core attributes no unconfirmed capabilities: a Legacy driver confirms only `topology.single_node`. Standard transports have verified capabilities for Test Kitchen `>= 4.3.0, < 5`: `ssh` accepts `ssh` v1 with execute, upload, download; `exec` accepts `local` v1 with execute and upload. Other transports are unknown. For Legacy drivers, `execute` and `upload` are guaranteed by the Kitchen transport contract.
- A Native provisioner or verifier combined with a Legacy driver is checked in `finalize_config!`, while Kitchen loads the configuration (the point at which Kitchen itself rejects static configuration errors): a multi-node topology or a requirement the Legacy driver or transport cannot confirm is a `ConfigurationError` before any resource exists. Because Kitchen loads all instances, such an error stops every command for the project until the configuration is fixed. The message names the plugin, driver, instance and configuration key, explains Legacy mode, suggests a fix per problem and states that every command fails until it is fixed:

  ```
  Kitchen::Provisioner::Example cannot run with driver Kitchen::Driver::Dummy in <single-debian-13>:
    - driver.topology declares 2 nodes, but this driver creates one node
  The driver does not implement the kitchen-multinode-core contract (Legacy mode), so it provides
  a single node and confirms no multi-node capabilities.
  To fix:
    - use a driver that supports kitchen-multinode-core, or remove driver.topology (or reduce it to one node) for this suite
  This check runs while Kitchen loads kitchen.yml, so every kitchen command fails until it is fixed.
  ```

## `kitchen exec` and `kitchen login`

Test Kitchen runs both commands through `instance.transport.connection(state)`, which needs single-machine state keys a Native driver does not write. Core prepends `Kitchen::Multinode::InstanceCommands` to `Kitchen::Instance`: when the driver is Native, both commands go through `Context` and `Connections` (per-node transport, endpoint selection, secrets in memory only). Instances with a Legacy driver keep Kitchen's behaviour.

```bash
kitchen exec stand-fake -c hostname                     # every node, one after another
KITCHEN_NODE=node-a,node-b kitchen exec stand-fake -c hostname
kitchen login stand-fake                                # the topology controller (or the only node)
KITCHEN_NODE=node-b kitchen login stand-fake
```

- Nodes are selected with the `KITCHEN_NODE` environment variable (comma-separated); Kitchen's `exec` and `login` commands accept no extra options. An unknown node is a `ConfigurationError` before anything runs.
- `exec` runs the command on every selected node, closes every connection and then raises one `Kitchen::Transport::TransportFailed` listing every failed node (exit code of the first failure).
- `login` opens exactly one node: `KITCHEN_NODE`, else the topology `controller`, else the only node; otherwise a `ConfigurationError` asks for `KITCHEN_NODE`. The node's connection must implement `login_command` (the standard `ssh` transport does; the SSH password is never put on the command line).
- Depends on `Kitchen::Instance#remote_exec`, `#login` and the private `#guest_state`, pinned by `spec/unit/kitchen_internals_spec.rb`.

## Verifiers that are not Native

Standard Kitchen verifiers read connection data of a single machine from the instance transport and the Kitchen state. A Native driver publishes its nodes only in the inventory (`state[:multinode]`), so a verifier that does not implement the contract cannot reach the nodes of a Native instance on its own. Core ships the `multinode` verifier, which runs a standard verifier once per node:

```yaml
verifier:
  name: multinode
  delegate:                        # any standard verifier and its settings
    name: inspec
    reporter: ["cli", "junit2:reports/%{node}.xml"]
  nodes: [node-a, node-b]          # default: every node
  node_config:                     # per-node settings, deep-merged over delegate
    node-a: { inspec_tests: [test/integration/node-a] }
```

- For every node the delegate gets a **copy** of the state extended with the node's endpoint (mapped by the Core endpoint adapters: `ssh` v1, `local` v1) and `multinode_node: <name>` (the shell verifier exports it as `KITCHEN_MULTINODE_NODE`). The persisted state is unchanged.
- `%{node}` in any delegate string setting is replaced with the node name.
- Every selected node is verified; failures are collected into one `ActionFailed` naming each node.
- **Passwords are never handed to the delegate**: Kitchen's shell verifier logs and exports the state, kitchen-inspec logs its options at debug level. `password_ref` is dropped when the endpoint also has `key_ref`; a node with only `password_ref` is an `EndpointError`.
- A delegate whose class declares `no_parallel_for :verify` is serialized across instances as Kitchen would serialize it directly.
- Rejected while Kitchen loads `kitchen.yml` (`ConfigurationError`, every command fails until fixed): missing delegate, a Native or `multinode` delegate, unknown nodes, nodes with a per-node transport override, an instance transport that accepts no endpoint type with a Core adapter, and `host`/`port` in kitchen-inspec settings.
- With a Legacy driver the delegate runs once on the `default` node with the unchanged state.

### kitchen-inspec

Verified against kitchen-inspec 3.1.0 and inspec-core 7.3.4 on Test Kitchen 4.3.0.

`Kitchen::Verifier::Inspec#call` does not open a Kitchen connection. It builds InSpec (Train) options from `instance.transport.diagnose.merge(state)` and selects a backend by the class name of the instance transport (`runner_options_for_<name>`). Consequences for multi-node instances, and what the `multinode` verifier does about them:

- **Endpoint types.** Only nodes reachable through the standard `ssh` (`ssh` v1 endpoint) or `exec` (`local` v1 endpoint) transports can be verified; kitchen-inspec also knows `winrm`, `dokken` and `dockercli`, which Core does not map. Nodes with a custom endpoint type (a Native transport such as `mn_local`) cannot be verified with kitchen-inspec at all: any other transport name is a `Kitchen::UserError` ("does not support the X Transport"). Drivers whose nodes should be verified with InSpec must publish an `ssh` v1 endpoint.
- **Per-node transport overrides** in the topology are ignored: kitchen-inspec always uses `instance.transport`. The `multinode` verifier rejects such nodes.
- **`host` and `port`** in the verifier configuration take precedence over the state, so setting them sends every node's checks to the same machine. The `multinode` verifier rejects them.
- **Reports.** `output` and `reporter` paths support only `%{platform}` and `%{suite}`; an unknown key such as `%{node}` raises `KeyError`. Reports of different nodes overwrite each other unless the paths differ per node; use the `multinode` verifier's `%{node}` (replaced before kitchen-inspec formats the path) or `node_config`.
- **Inputs are cached across runs in one process.** `Inspec::InputRegistry` is a singleton with `cache_inputs` enabled by default; on equal priority the last value set wins. An input set for one node and not for the next keeps the previous node's value. kitchen-inspec cannot disable the cache (`cache_inputs: false` is ignored). The same applies between suites in one `kitchen` run. Not solved by the `multinode` verifier: set every input for every node, or give inputs node-specific names.
- InSpec runs are not thread-safe; kitchen-inspec declares `no_parallel_for :verify`. The `multinode` verifier verifies nodes one after another and honours the declaration across instances.
- kitchen-inspec logs its runner options, including a password, at debug level; the `multinode` verifier never passes passwords (see above).

## Lifecycle API

```ruby
lifecycle = multinode_context(state).lifecycle
lifecycle.supported?(:snapshot)            # true only when confirmed
lifecycle.reboot("node-a", "node-b")
lifecycle.snapshot("node-b", name: "base")
lifecycle.restore("node-b", name: "base")
```

| Operation | Capability | Driver method |
|---|---|---|
| `reboot(*nodes)` | `lifecycle.reboot` | `reboot_node(node, state)` |
| `stop(*nodes)` | `lifecycle.stop` | `stop_node(node, state)` |
| `start(*nodes)` | `lifecycle.start` | `start_node(node, state)` |
| `snapshot(*nodes, name:)` | `lifecycle.snapshot` | `snapshot_node(node, name, state)` |
| `restore(*nodes, name:)` | `lifecycle.restore` | `restore_node(node, name, state)` |

- Runs only when the capability is `true`, or `probe` and confirmed by the driver probe (once per context). Otherwise `CapabilityError`; Legacy drivers support none.
- Only nodes of the current instance; snapshot names are DNS labels.
- Before each node operation its connection is closed; afterwards the inventory is re-read from state, so a driver that changes an endpoint (for example a new address after restore) updates the inventory in `state` and the next connection follows it.
- A declared but unimplemented operation is a `ContractViolation`.
- The Kitchen lifecycle (`create`, `converge`, `verify`, `destroy`) is unchanged; these operations run inside a Kitchen action and Kitchen persists the state afterwards.

## Contract testing

The `kitchen-multinode-contract-testing` gem checks a plugin against this contract: static rules for every plugin type and live lifecycle examples for drivers. See [contract-testing/README.md](../contract-testing/README.md).

## Errors

| Class | Kitchen base | When |
|---|---|---|
| `ConfigurationError`, `TopologyError`, `CapabilityError`, `IncompatibleAPIError`, `EndpointError` | `Kitchen::UserError` | Before create; configuration or environment |
| `ContractViolation`, `InventoryError` | `Kitchen::ClientError` | A plugin violated the contract |

## Versioning

Schemas carry `$id` `urn:kitchen-multinode:schema:<name>:v<N>` and `schema_version`. Incompatible changes require a new schema version and, for plugin-facing changes, a new API version.
