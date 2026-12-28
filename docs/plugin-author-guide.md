# Plugin author guide

How to make a Test Kitchen plugin Native for `kitchen-multinode-core`. The normative reference is the [plugin contract](plugin-contract.md); complete, tested reference implementations live in [`spec/fixtures/prototype/plugins/`](../spec/fixtures/prototype/plugins/kitchen) (`mn_fake` driver, `mn_local` transport, `mn_fake` provisioner and verifier).

Opting in is voluntary: an unchanged plugin keeps working in Legacy mode as a single node.

## 1. Dependencies

```ruby
# your-plugin.gemspec
spec.add_dependency "kitchen-multinode-core", "~> 0.1.0.pre"
spec.add_dependency "test-kitchen", ">= 4.3.0", "< 5"

# Gemfile
group :development, :test do
  gem "kitchen-multinode-contract-testing"
end
```

Ship `capabilities.yml` inside the gem (add it to `spec.files`).

## 2. Driver

```ruby
require "kitchen"
require "kitchen/multinode"

module Kitchen
  module Driver
    class Example < Kitchen::Driver::Base
      include Kitchen::Multinode::Mixins::Driver

      kitchen_driver_api_version 2
      multinode_api_version 1
      multinode_capabilities_path File.expand_path("example/capabilities.yml", __dir__)

      RESOURCES_KEY = :example_resources        # driver-private, never :multinode or :managed_vm

      def create(state)
        topology = multinode_preflight!         # first line: rejects bad config before any resource
        nodes = Kitchen::Multinode::Schema.plain(state.dig(:multinode, :nodes) || {})

        topology.nodes.each do |node|
          next if nodes.key?(node.name)         # resume after a partial create
          id = backend.create_vm(name: "#{instance.name}-#{node.name}", cpus: node.cpus, memory: node.memory_bytes,
                                 image: resolve_image(node.platform, node.kind))
          (state[RESOURCES_KEY] ||= []) << id   # record immediately; Kitchen persists state even if create fails later
          nodes[node.name] = {
            "kind" => node.kind || multinode_capabilities.default_kind,
            "platform" => node.platform,
            "internal_address" => backend.address(id),
            "access" => { "ssh" => { "endpoint_schema" => 1, "host" => backend.public_host(id),
                                     "port" => backend.ssh_port(id), "user" => "kitchen",
                                     "key_ref" => "/run/kitchen/#{instance.name}/id_ed25519" } },
          }
          Kitchen::Multinode::Inventory.build(instance: instance.name, nodes:).store(state)
        end
      end

      def destroy(state)                        # idempotent: missing resources are not an error
        Array(state[RESOURCES_KEY]).each { |id| backend.delete_vm(id, missing_ok: true) }
      end

      # Backend-specific checks of the normalized topology; return problems, do not raise.
      def validate_topology(topology)
        topology.nodes.select { |n| n.cpus && n.cpus > 64 }.map { |n| "node #{n.name}: at most 64 cpus" }
      end

      # Only for capabilities declared as "probe"; answer available / unavailable / unknown.
      def probe_capabilities(paths)
        paths.to_h { |path| [path, path == "lifecycle.snapshot" && backend.snapshots_enabled? ? "available" : "unknown"] }
      end

      # Lifecycle operations declared true or probe in capabilities.yml.
      def reboot_node(node, state)
        backend.reboot(vm_id(node, state))
      end

      # A changed endpoint (new address) goes back into the inventory in state;
      # Core re-reads it and the next connection follows.
      def restore_node(node, name, state)
        id = vm_id(node, state)
        backend.restore(id, snapshot: name)
        nodes = Kitchen::Multinode::Schema.plain(state.dig(:multinode, :nodes))
        nodes[node]["access"]["ssh"]["host"] = backend.public_host(id)
        Kitchen::Multinode::Inventory.build(instance: instance.name, nodes:).store(state)
      end
    end
  end
end
```

```yaml
# example/capabilities.yml
schema_version: 1
plugin_type: driver
compute: { kinds: [vm], default_kind: vm, mixed: false }
topology: { single_node: true, multi_node: true, mixed_platforms: true }
network: { isolation: true }
lifecycle: { reboot: true, stop: false, start: false, snapshot: probe, restore: probe }
access:
  vm: { ssh: [1] }
```

Users then write:

```yaml
driver:
  name: example
  topology:
    defaults: { kind: vm, cpus: 2, memory: 2Gi }
    nodes: { control: {}, node-a: {}, node-b: {} }
  requires:
    lifecycle: { snapshot: true }
```

## 3. Transport

Standard `ssh` and `exec` work without changes (Core maps `ssh` v1 and `local` v1 endpoints). A Native transport is needed for a new endpoint type:

```ruby
class Kitchen::Transport::ExampleExec < Kitchen::Transport::Base
  include Kitchen::Multinode::Mixins::Transport

  kitchen_transport_api_version 1
  multinode_api_version 1
  multinode_capabilities_path File.expand_path("example_exec/capabilities.yml", __dir__)

  def validate_endpoint(type, endpoint)
    endpoint["pod"].to_s.empty? ? ["pod is required"] : []
  end

  # Called on a transport object dedicated to one node.
  def connection_for(node, type, endpoint, state, &block)
    Connection.new(pod: endpoint.fetch("pod"), logger:, &block)
  end
end
```

```yaml
schema_version: 1
plugin_type: transport
accepts: { example_exec: [1] }
operations: [execute, upload, download]
```

## 4. Provisioner and verifier

```ruby
class Kitchen::Provisioner::Example < Kitchen::Provisioner::Base
  include Kitchen::Multinode::Mixins::Provisioner

  multinode_api_version 1
  multinode_capabilities_path File.expand_path("example/capabilities.yml", __dir__)   # requires: operations: [execute, upload]

  def call(state)
    context = multinode_context(state)
    context.with_connections do |nodes|            # closed afterwards, also on error
      nodes.each { |name, conn| conn.upload(sandbox_path, "/tmp/kitchen") }
      controller = context.topology.controller&.name || context.node_names.first
      nodes.fetch(controller).execute("run-orchestration")
      context.lifecycle.reboot("node-a") if context.lifecycle.supported?(:reboot)
    end
  rescue Kitchen::Transport::TransportFailed => e
    raise ActionFailed, e.message
  end
end
```

The same code runs with a Legacy driver: the only node is `default`. Combinations a Legacy driver cannot satisfy are rejected when Kitchen loads `kitchen.yml`.

## 5. Contract tests

```ruby
require "kitchen/multinode/contract_testing/rspec"

RSpec.describe Kitchen::Driver::Example do
  it_behaves_like "a kitchen-multinode plugin"
  it_behaves_like "a kitchen-multinode driver lifecycle" do   # needs the real backend
    let(:kitchen_config) { { driver: { name: "example", topology: { nodes: { "a" => {}, "b" => {} } } }, ... } }
  end
end
```

See [contract-testing/README.md](../contract-testing/README.md) for every rule.

## 6. Pitfalls found while building Core

| Pitfall | Do this |
|---|---|
| Kitchen persists state after a failed action, but there is no checkpoint during an action | Record each resource ID in state right after creating it; make `create` resumable and `destroy` idempotent |
| State is read with `YAML.safe_load` | Store only strings, numbers, booleans, arrays and hashes; no symbols as values, no objects |
| Kitchen writes plugin defaults into the hash passed to a plugin constructor | Pass copies when you build plugins yourself |
| `Kitchen::Transport::Ssh::Connection#inspect` prints the SSH password | Never inspect, log or embed connection objects in messages; prefer `key_ref` to `password_ref` |
| Kitchen SSH ignores the key when a password is set | Publish either `key_ref` or `password_ref`, not both |
| Secrets in inventory | Only `*_ref` references (`env:NAME`, `file:/path`, `/path`); key material and secret-looking keys are rejected |
| Validation in `finalize_config!` breaks every command, including `kitchen list` | Validate infrastructure-dependent things in `create` via `multinode_preflight!` |
| `ActionFailed` details go to `.kitchen/logs/<instance>.log`, not to the console | Raise `Kitchen::UserError` subclasses for configuration problems so users see them |
| `ManagedVMLifecycle` (Test Kitchen 4.3) is single-VM and owns the `managed_vm` state key | Do not combine it with a multi-node driver |
| On Ruby 3.1, `kitchen <action> -c N` can fail in `YAML.dump` with "wrong number of arguments (given 1, expected 0)": Psych requires `stringio` lazily and parallel action threads race on it | Core loads `stringio` at require time; plugins that do not load Core should do the same |
