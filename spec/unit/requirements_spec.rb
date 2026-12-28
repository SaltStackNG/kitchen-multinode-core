# frozen_string_literal: true

RSpec.describe Kitchen::Multinode::Requirements do
  def topology(nodes)
    Kitchen::Multinode::Topology.normalize({ nodes: }, platform: "debian-13")
  end

  it "derives requirements from a multi-node, mixed topology" do
    requirements = described_class.derive(
      topology("a" => { kind: "vm" }, "b" => { kind: "container", platform: "ubuntu-24.04" })
    )
    expect(requirements.items.map(&:to_s)).to contain_exactly(
      "topology.multi_node", "topology.mixed_platforms",
      "compute.kinds[vm]", "compute.kinds[container]", "compute.mixed"
    )
    expect(requirements.items.map(&:sources).uniq).to eq([["topology"]])
  end

  it "derives single_node for one node and no kind requirement when the driver chooses" do
    expect(described_class.derive(topology("a" => nil)).items.map(&:to_s)).to eq(["topology.single_node"])
  end

  it "parses suite requirements" do
    requirements = described_class.parse(
      { lifecycle: { snapshot: true }, operations: %w[execute upload] }, source: "driver.requires"
    )
    expect(requirements.infrastructure.map(&:to_s)).to eq(["lifecycle.snapshot"])
    expect(requirements.operations.map(&:member)).to eq(%w[execute upload])
  end

  it "treats nil as no requirements" do
    expect(described_class.parse(nil, source: "x")).to be_empty
  end

  it "merges duplicates and keeps every source" do
    merged = described_class.parse({ topology: { multi_node: true } }, source: "driver.requires")
      .merge(described_class.derive(topology("a" => nil, "b" => nil)))
    item = merged.items.find { |i| i.to_s == "topology.multi_node" }
    expect(item.sources).to eq(["driver.requires", "topology"])
    expect(merged.items.size).to eq(1)
  end

  it "rejects malformed requirements with the source in the message" do
    expect { described_class.parse({ lifecycle: { snapshot: false } }, source: "driver.requires") }
      .to raise_error(Kitchen::Multinode::ConfigurationError, %r{requirements from driver.requires.*/lifecycle/snapshot}m)
    expect { described_class.parse({ gpu: { cuda: true } }, source: "driver.requires") }
      .to raise_error(Kitchen::Multinode::ConfigurationError, /gpu/)
  end
end
