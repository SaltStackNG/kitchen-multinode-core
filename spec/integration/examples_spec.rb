# frozen_string_literal: true

require "yaml"
require_relative "../support/kitchen_project"

EXAMPLES = File.expand_path("../../examples", __dir__)

RSpec.describe "Examples" do
  def load_example(name)
    YAML.safe_load_file(File.join(EXAMPLES, name, "kitchen.yml"))
  end

  describe "two-node-fake" do
    let(:project) { KitchenProject.new(load_example("two-node-fake")) }

    after { project.cleanup }

    it "passes kitchen test for every suite in parallel" do
      result = project.kitchen("test", "-c", "2")
      expect(result.success?).to be(true), result.output
      expect(result.output).to include("Finished testing <stand-fake>").and include("Finished testing <lifecycle-fake>")
      expect(Dir.exist?(project.stand_dir("stand-fake"))).to be(false)
      expect(Dir.exist?(project.stand_dir("lifecycle-fake"))).to be(false)
    end
  end

  describe "kubevirt-salt" do
    let(:config) { load_example("kubevirt-salt") }

    it "declares a topology and requirements that match the v1 schemas" do
      topology = Kitchen::Multinode::Topology.normalize(config.dig("driver", "topology"), platform: "debian-13")
      expect(topology.node_names).to eq(%w[control node-a node-b])
      expect(topology.controller.name).to eq("control")
      expect(topology.nodes.map(&:memory_bytes).uniq).to eq([2 * 1024**3])

      requirements = Kitchen::Multinode::Requirements.derive(topology)
        .merge(Kitchen::Multinode::Requirements.parse(config.dig("driver", "requires"), source: "driver.requires"))
      expect(requirements.items.map(&:to_s)).to contain_exactly("topology.multi_node", "compute.kinds[vm]", "network.isolation")
    end
  end
end
