# frozen_string_literal: true

require "tmpdir"
require_relative "../support/kitchen_instance"

RSpec.describe Kitchen::Multinode::Context do
  include KitchenInstanceHelper

  def config(transport: { name: "mn_local" }, topology: { nodes: { "node-a" => {}, "node-b" => {} } })
    {
      driver: { name: "mn_fake", topology:, snapshot_probe: "available" },
      transport:,
      provisioner: { name: "mn_fake" },
      verifier: { name: "mn_fake" },
      platforms: [{ name: "fake" }],
      suites: [{ name: "pair" }],
    }
  end

  # Creates the stand through the real driver and returns [instance, state].
  def created(**kwargs)
    instance = kitchen_instance(config(**kwargs))
    state = {}
    instance.driver.create(state)
    [instance, state]
  end

  describe "Native mode" do
    it "exposes topology, inventory and node names" do
      instance, state = created
      context = described_class.new(instance, state)
      expect(context.mode).to eq(:native)
      expect(context.topology.node_names).to eq(%w[node-a node-b])
      expect(context.node_names).to eq(%w[node-a node-b])
      expect(context.inventory.instance).to eq(instance.name)
    end

    it "explains a missing inventory" do
      instance = kitchen_instance(config)
      expect { described_class.new(instance, {}).node_names }
        .to raise_error(Kitchen::Multinode::InventoryError, /no inventory .* run `kitchen create pair-fake`/)
    end

    it "opens one connection and one transport object per node, and closes all on error" do
      instance, state = created
      context = described_class.new(instance, state)
      opened = nil
      expect do
        context.with_connections do |nodes|
          opened = nodes.map { |name, conn| [name, conn] }.to_h
          expect(nodes.fetch("node-a")).to equal(opened["node-a"])
          raise "boom"
        end
      end.to raise_error("boom")

      expect(opened.values.map(&:object_id).uniq.size).to eq(2)
      expect(opened.values.map { |c| c.instance_variable_get(:@closed) }).to all(be(true))
      transports = context.connections.instance_variable_get(:@transports)
      expect(transports).to be_empty
    end

    it "uses a separate transport object per node, not the instance transport" do
      instance, state = created
      connections = described_class.new(instance, state).connections
      connections.fetch("node-a")
      connections.fetch("node-b")
      transports = connections.instance_variable_get(:@transports).values
      expect(transports.map(&:object_id).uniq.size).to eq(2)
      expect(transports).not_to include(instance.transport)
      connections.close
    end

    it "refuses nodes outside the inventory of the current instance" do
      instance, state = created
      expect { described_class.new(instance, state).connection("node-z") }
        .to raise_error(Kitchen::Multinode::InventoryError, /no node "node-z"/)
    end

    it "keeps closing other nodes when one close fails" do
      instance, state = created
      context = described_class.new(instance, state)
      a = context.connection("node-a")
      b = context.connection("node-b")
      allow(a).to receive(:close).and_raise(IOError, "broken pipe")
      expect(instance.logger).to receive(:warn).with(/Failed to close connection to node node-a: IOError/)
      context.connections.close
      expect(b.instance_variable_get(:@closed)).to be(true)
    end

    it "rejects an endpoint the Native transport considers invalid" do
      instance, state = created
      state[:multinode][:nodes][:"node-a"][:access][:local_dir][:path] = "relative/path"
      expect { described_class.new(instance, state).connection("node-a") }
        .to raise_error(Kitchen::Multinode::EndpointError, /local_dir endpoint rejected .*absolute directory path/m)
    end

    def ssh_instance_with(endpoint)
      instance = kitchen_instance(config(transport: { name: "ssh" }, topology: { nodes: { "node-a" => {} } }))
      state = {}
      Kitchen::Multinode::Inventory.build(instance: instance.name, nodes: {
        "node-a" => { kind: "fake", platform: "fake",
                      access: { ssh: { endpoint_schema: 1, host: "192.0.2.10", port: 2222, user: "kitchen" }.merge(endpoint) } },
      }).store(state)
      [instance, state]
    end

    it "connects the standard ssh transport through the endpoint adapter with a key reference" do
      Dir.mktmpdir do |dir|
        key = File.join(dir, "id_ed25519").tap { |f| File.write(f, "key") }
        instance, state = ssh_instance_with(key_ref: key)
        before = Marshal.load(Marshal.dump(state))

        connection = described_class.new(instance, state).connection("node-a")
        expect(connection).to be_a(Kitchen::Transport::Ssh::Connection)
        description = connection.send(:to_s)
        expect(description).to start_with("kitchen@192.0.2.10<")
        expect(description).to match(/:port\s*=>\s*2222/).and include(key)
        expect(state).to eq(before)
      end
    end

    it "resolves password references in memory only; Kitchen then ignores the key" do
      ENV["MN_SPEC_PASSWORD"] = "hunter2"
      instance, state = ssh_instance_with(password_ref: "env:MN_SPEC_PASSWORD")
      before = Marshal.load(Marshal.dump(state))

      connection = described_class.new(instance, state).connection("node-a")
      expect(connection.instance_variable_get(:@options)[:password]).to eq("hunter2")
      expect(state).to eq(before)
      expect(state.to_s).not_to include("hunter2")
    ensure
      ENV.delete("MN_SPEC_PASSWORD")
    end

    it "builds a per-node transport of another type from the node override" do
      instance = kitchen_instance(config(topology: { nodes: { "node-a" => {}, "node-b" => { transport: { name: "exec" } } } }))
      state = {}
      Kitchen::Multinode::Inventory.build(instance: instance.name, nodes: {
        "node-a" => { kind: "fake", platform: "fake", access: { local_dir: { endpoint_schema: 1, path: KitchenProject::REPO_ROOT } } },
        "node-b" => { kind: "fake", platform: "fake", access: { local: { endpoint_schema: 1 } } },
      }).store(state)
      connections = described_class.new(instance, state).connections

      expect(connections.fetch("node-b")).to be_a(Kitchen::Transport::Exec::Connection)
      expect(connections.fetch("node-a")).to be_a(Kitchen::Transport::MnLocal::Connection)
      transport = connections.instance_variable_get(:@transports)["node-b"]
      expect(transport.send(:config)[:kitchen_root]).to eq(instance.transport.send(:config)[:kitchen_root])
      connections.close
    end

    it "explains when the node transport accepts none of the node endpoints" do
      instance = kitchen_instance(config(topology: { nodes: { "node-a" => { transport: { name: "exec" } } } }))
      state = {}
      Kitchen::Multinode::Inventory.build(instance: instance.name, nodes: {
        "node-a" => { kind: "fake", platform: "fake", access: { local_dir: { endpoint_schema: 1, path: KitchenProject::REPO_ROOT } } },
      }).store(state)
      expect { described_class.new(instance, state).connection("node-a") }
        .to raise_error(Kitchen::Multinode::EndpointError,
          /node node-a: transport Kitchen::Transport::Exec accepts local v1; inventory offers local_dir v1/)
    end

    it "masks SSH passwords when a close error embeds the connection" do
      instance, state = created
      context = described_class.new(instance, state)
      a = context.connection("node-a")
      allow(a).to receive(:close).and_raise(RuntimeError, 'boom #<Conn :password=>"hunter2">')
      expect(instance.logger).to receive(:warn) { |msg| expect(msg).not_to include("hunter2") }
      context.connections.close
    end
  end

  describe "Legacy mode" do
    let(:instance) do
      kitchen_instance(driver: { name: "dummy" }, transport: { name: "exec" }, provisioner: { name: "mn_fake" },
                       verifier: { name: "mn_fake" }, platforms: [{ name: "fake" }], suites: [{ name: "single" }])
    end

    it "offers the single default node through the instance transport" do
      context = described_class.new(instance, {})
      expect(context.mode).to eq(:legacy)
      expect(context.inventory).to be_nil
      expect(context.node_names).to eq(["default"])
      expect(context.topology.node_names).to eq(["default"])
      context.with_connections do |nodes|
        expect(nodes.fetch("default")).to be_a(Kitchen::Transport::Exec::Connection)
        expect { nodes.fetch("node-a") }.to raise_error(Kitchen::Multinode::ConfigurationError, /only "default"/)
      end
    end

    it "supports no lifecycle operations" do
      lifecycle = described_class.new(instance, {}).lifecycle
      expect(Kitchen::Multinode::LifecycleAPI::OPERATIONS.map { |op| lifecycle.supported?(op) }).to all(be(false))
      expect { lifecycle.reboot("default") }.to raise_error(Kitchen::Multinode::CapabilityError, /not supported/)
    end
  end
end
