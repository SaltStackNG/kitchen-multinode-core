# frozen_string_literal: true

RSpec.describe Kitchen::Multinode::Topology do
  def normalize(raw, platform: "debian-13")
    described_class.normalize(raw, platform:)
  end

  it "normalizes nodes with defaults, per-node overrides and the instance platform" do
    topology = normalize({
      controller: "control",
      defaults: { kind: "vm", cpus: 2, memory: "2Gi", options: { disk: { size: "10Gi" } } },
      nodes: {
        control: { kind: "system_container" },
        "node-a": { cpus: 4, options: { disk: { bus: "virtio" } } },
        "node-b": { platform: "ubuntu-24.04", transport: { name: "kubernetes_exec" } },
      }
    })

    expect(topology.node_names).to eq(%w[control node-a node-b])
    expect(topology.controller.name).to eq("control")
    expect(topology["control"].kind).to eq("system_container")
    expect(topology["node-a"]).to have_attributes(kind: "vm", cpus: 4, memory: "2Gi", platform: "debian-13")
    expect(topology["node-a"].options).to eq("disk" => { "size" => "10Gi", "bus" => "virtio" })
    expect(topology["node-a"].memory_bytes).to eq(2 * 1024**3)
    expect(topology["node-b"].platform).to eq("ubuntu-24.04")
    expect(topology["node-b"].transport_name).to eq("kubernetes_exec")
    expect(topology["node-a"].transport_name).to be_nil
    expect(topology.platforms).to eq(%w[debian-13 ubuntu-24.04])
    expect(topology.kinds).to eq(%w[system_container vm])
    expect(topology).to be_multi_node
  end

  it "accepts nodes without settings and lets the driver choose the kind" do
    topology = normalize({ nodes: { "a" => nil, "b" => {} } })
    expect(topology.nodes.map(&:kind)).to eq([nil, nil])
    expect(topology.kinds).to eq([])
    expect(topology.controller).to be_nil
  end

  it "gives a Native driver without topology a single node named default" do
    [nil, {}].each do |raw|
      topology = normalize(raw)
      expect(topology.node_names).to eq(["default"])
      expect(topology).not_to be_multi_node
    end
  end

  it "is immutable" do
    topology = normalize({ nodes: { "a" => { options: { x: "y" } } } })
    expect(topology).to be_frozen
    expect(topology.nodes).to be_frozen
    expect(topology["a"].options).to be_frozen
    expect { topology["a"].kind = "vm" }.to raise_error(FrozenError)
  end

  it "raises a configuration error for unknown nodes" do
    expect { normalize({ nodes: { "a" => nil } }).fetch("b") }
      .to raise_error(Kitchen::Multinode::TopologyError, /unknown node "b"/)
  end

  describe "validation" do
    {
      "empty nodes" => [{ nodes: {} }, %r{/nodes}],
      "invalid node name" => [{ nodes: { "Node_A" => nil } }, /Node_A/],
      "unknown node setting" => [{ nodes: { "a" => { cpu: 2 } } }, %r{/nodes/a}],
      "non-positive cpus" => [{ nodes: { "a" => { cpus: 0 } } }, %r{/nodes/a/cpus}],
      "memory without unit" => [{ nodes: { "a" => { memory: "2048" } } }, %r{/nodes/a/memory}],
      "invalid kind" => [{ nodes: { "a" => { kind: "VM" } } }, %r{/nodes/a/kind}],
      "transport without name" => [{ nodes: { "a" => { transport: {} } } }, %r{/nodes/a/transport}],
      "unknown top-level key" => [{ nodes: { "a" => nil }, nodez: {} }, /nodez/],
      "unsupported schema version" => [{ schema_version: 2, nodes: { "a" => nil } }, %r{/schema_version}],
    }.each do |label, (raw, message)|
      it "rejects #{label}" do
        expect { normalize(raw) }.to raise_error(Kitchen::Multinode::TopologyError, message)
      end
    end

    it "rejects a controller that is not a declared node" do
      expect { normalize({ controller: "ctl", nodes: { "a" => nil } }) }
        .to raise_error(Kitchen::Multinode::TopologyError, /controller "ctl" is not a declared node/)
    end

    it "reports every problem at once" do
      normalize({ nodes: { "a" => { cpus: 0, memory: "1" } } })
    rescue Kitchen::Multinode::TopologyError => e
      expect(e.message).to include("/nodes/a/cpus").and include("/nodes/a/memory")
    end

    it "is a Kitchen::UserError" do
      expect { normalize({ nodes: {} }) }.to raise_error(Kitchen::UserError)
    end
  end
end
