# frozen_string_literal: true

require "json"

RSpec.describe Kitchen::Multinode::Inventory do
  let(:nodes) do
    {
      "node-a" => {
        kind: "vm", platform: "debian-13", internal_address: "10.10.0.11",
        access: { ssh: { endpoint_schema: 1, host: "192.0.2.10", port: 2222, user: "kitchen", key_ref: "/run/kitchen/key" } },
      },
      "node-b" => {
        kind: "container", platform: "debian-13", internal_address: "node-b.kitchen.svc",
        access: { kubernetes_exec: { endpoint_schema: 1, context: "test", namespace: "kitchen", pod: "node-b",
                                     container: "main", token_ref: "env:KUBE_TOKEN" } },
      },
    }
  end
  let(:inventory) { described_class.build(instance: "pair-debian-13", nodes:) }

  def build_with(endpoint)
    described_class.build(instance: "i", nodes: { "a" => { kind: "vm", platform: "p", access: { custom: endpoint } } })
  end

  it "exposes nodes and typed endpoints" do
    expect(inventory.node_names).to eq(%w[node-a node-b])
    expect(inventory.node("node-a").endpoint(:ssh)).to include("host" => "192.0.2.10", "port" => 2222)
    expect(inventory.node("node-b").endpoint_types).to eq(["kubernetes_exec"])
    expect(inventory).to be_frozen
    expect(inventory.node("node-a").access).to be_frozen
  end

  it "raises for an unknown node" do
    expect { inventory.node("node-c") }.to raise_error(Kitchen::Multinode::InventoryError, /no node "node-c"/)
  end

  it "round-trips through Kitchen state as YAML" do
    state = {}
    inventory.store(state)
    Dir.mktmpdir do |dir|
      file = Kitchen::StateFile.new(dir, "pair-debian-13")
      file.write(state)

      restored = described_class.from_state(file.read)
      expect(restored.to_h).to eq(inventory.to_h)
    end
  end

  it "returns nil when state holds no inventory" do
    expect(described_class.from_state({ last_action: "create" })).to be_nil
  end

  it "exports derived JSON" do
    expect(JSON.parse(inventory.to_json)).to eq(inventory.to_h)
    expect(JSON.parse(inventory.to_json)["schema_version"]).to eq(1)
  end

  describe "secrets" do
    %w[password ssh_key private_key token api_secret passphrase key credentials].each do |field|
      it "rejects #{field} given as a value" do
        expect { build_with(endpoint_schema: 1, field => "hunter2") }
          .to raise_error(Kitchen::Multinode::InventoryError) { |e|
            expect(e.message).not_to include("hunter2")
            expect(e.message).to include("property name #{field.inspect}").and include("*_ref")
          }
      end
    end

    it "rejects private key material in any field without echoing it" do
      pem = "-----BEGIN OPENSSH PRIVATE KEY-----\nb3BlbnNzaC1rZXktdjEAAAAA\n-----END OPENSSH PRIVATE KEY-----"
      expect { build_with(endpoint_schema: 1, note: pem) }
        .to raise_error(Kitchen::Multinode::InventoryError) { |e| expect(e.message).not_to include("b3BlbnNzaC1rZXktdjEAAAAA") }
    end

    it "accepts references" do
      expect(build_with(endpoint_schema: 1, password_ref: "vault:kv/kitchen#password").node("a").endpoint_types).to eq(["custom"])
    end

    it "rejects empty references" do
      expect { build_with(endpoint_schema: 1, key_ref: "") }.to raise_error(Kitchen::Multinode::InventoryError, /key_ref/)
    end
  end

  describe "validation" do
    it "requires kind, platform and at least one endpoint" do
      expect { described_class.build(instance: "i", nodes: { "a" => { kind: "vm", access: {} } }) }
        .to raise_error(Kitchen::Multinode::InventoryError) { |e|
          expect(e.message).to include("platform").and include("/nodes/a/access")
        }
    end

    it "requires endpoint_schema and scalar endpoint values" do
      expect { build_with(host: "h") }.to raise_error(Kitchen::Multinode::InventoryError, /endpoint_schema/)
      expect { build_with(endpoint_schema: 1, hosts: ["a"]) }.to raise_error(Kitchen::Multinode::InventoryError, /hosts/)
    end

    it "validates endpoint types with a Core schema" do
      bad = nodes.merge("node-a" => nodes["node-a"].merge(access: { ssh: { endpoint_schema: 1, host: "h", port: 70_000 } }))
      expect { described_class.build(instance: "i", nodes: bad) }
        .to raise_error(Kitchen::Multinode::InventoryError, %r{/nodes/node-a/access/ssh: .*port})
    end

    it "rejects an invalid internal address" do
      bad = nodes.merge("node-a" => nodes["node-a"].merge(internal_address: "not an address"))
      expect { described_class.build(instance: "i", nodes: bad) }
        .to raise_error(Kitchen::Multinode::InventoryError, /internal_address/)
    end

    it "is a contract violation (Kitchen::ClientError)" do
      expect { described_class.build(instance: "", nodes: {}) }.to raise_error(Kitchen::ClientError)
    end
  end

  describe "against the topology" do
    let(:topology) do
      Kitchen::Multinode::Topology.normalize(
        { nodes: { "node-a" => { kind: "vm" }, "node-b" => nil, "node-c" => nil } }, platform: "debian-13"
      )
    end

    it "reports nodes still missing after a partial create" do
      expect(inventory.missing_nodes(topology)).to eq(["node-c"])
      expect(inventory.complete?(topology)).to be(false)
      expect(inventory.validate_against!(topology)).to be(inventory)
    end

    it "rejects undeclared nodes and kind or platform mismatches" do
      other = Kitchen::Multinode::Topology.normalize(
        { nodes: { "node-a" => { kind: "container", platform: "ubuntu-24.04" } } }, platform: "debian-13"
      )
      expect { inventory.validate_against!(other) }.to raise_error(Kitchen::Multinode::InventoryError) { |e|
        expect(e.message).to include("node node-b is not declared")
        expect(e.message).to include("kind vm differs from requested container")
        expect(e.message).to include("platform debian-13 differs from requested ubuntu-24.04")
      }
    end
  end
end
