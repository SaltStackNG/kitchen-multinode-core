# frozen_string_literal: true

require_relative "../support/kitchen_project"

# verifier multinode: Kitchen's standard shell verifier run once per node.
RSpec.describe "verifier multinode", :integration do
  # Nodes of kind fake_local publish Core `local` v1 endpoints and use the standard exec transport, so every
  # node runs in the project directory; the shell verifier sees the node in its environment.
  def config_with(verifier:, kind: "fake_local", transport: { name: "exec" }, nodes: { "node-a" => {}, "node-b" => {} })
    {
      driver: { name: "mn_fake", topology: { defaults: { kind: }, nodes: } },
      transport:,
      provisioner: { name: "mn_fake" },
      verifier: { name: "multinode" }.merge(verifier),
      platforms: [{ name: "fake" }],
      suites: [{ name: "pair" }],
    }
  end

  RECORD = 'echo "$KITCHEN_MULTINODE_NODE" >> verified.log'

  let(:instance) { "pair-fake" }
  let(:project) { KitchenProject.new(config) }

  after { project.cleanup unless ENV["KEEP_KITCHEN_PROJECTS"] }

  def expect_success(result)
    expect(result.success?).to be(true), result.output
  end

  def verified_nodes
    path = File.join(project.root, "verified.log")
    File.exist?(path) ? File.readlines(path, chomp: true) : []
  end

  context "with the shell verifier as delegate" do
    let(:config) { config_with(verifier: { delegate: { name: "shell", command: RECORD } }) }

    it "verifies every node" do
      expect_success project.kitchen("verify", instance)

      expect(verified_nodes).to eq(%w[node-a node-b])
      expect(project.instance_log(instance)).to include("Verifying node node-a of <pair-fake> with Shell")
    end
  end

  context "with selected nodes" do
    let(:config) { config_with(verifier: { delegate: { name: "shell", command: RECORD }, nodes: ["node-b"] }) }

    it "verifies only those nodes" do
      expect_success project.kitchen("verify", instance)

      expect(verified_nodes).to eq(%w[node-b])
    end
  end

  context "with per-node settings and %{node}" do
    let(:config) do
      config_with(verifier: { delegate: { name: "shell", command: "touch verified-%{node}" },
                              node_config: { "node-b" => { command: "touch special-b" } } })
    end

    it "merges node settings over the delegate and substitutes the node name" do
      expect_success project.kitchen("verify", instance)

      expect(File.exist?(File.join(project.root, "verified-node-a"))).to be(true)
      expect(File.exist?(File.join(project.root, "special-b"))).to be(true)
      expect(File.exist?(File.join(project.root, "verified-node-b"))).to be(false)
    end
  end

  context "when a node fails verification" do
    let(:config) do
      config_with(verifier: { delegate: { name: "shell",
                                          command: "test \"$KITCHEN_MULTINODE_NODE\" != node-a && #{RECORD}" } })
    end

    it "still verifies the other nodes and reports every failed node" do
      result = project.kitchen("verify", instance)

      expect(result.success?).to be(false)
      expect(result.output).to include("Verify failed on instance <pair-fake>")
      expect(verified_nodes).to eq(%w[node-b])
      expect(project.instance_log(instance)).to include("verification failed on 1 node(s) of <pair-fake>", "node node-a:")
    end
  end

  context "with a Legacy driver" do
    let(:config) do
      {
        driver: { name: "dummy" },
        transport: { name: "exec" },
        provisioner: { name: "dummy" },
        verifier: { name: "multinode", delegate: { name: "shell", command: RECORD } },
        platforms: [{ name: "local" }],
        suites: [{ name: "single" }],
      }
    end

    it "verifies the single default node" do
      expect_success project.kitchen("verify", "single-local")

      expect(verified_nodes).to eq(%w[default])
    end
  end

  context "with configuration errors detected while Kitchen loads kitchen.yml" do
    shared_examples "rejected at load" do |message|
      it "fails every command with a diagnostic" do
        result = project.kitchen("list")

        expect(result.success?).to be(false)
        expect(result.output).to include("verifier multinode in <pair-fake>:", message)
      end
    end

    context "without a delegate" do
      let(:config) { config_with(verifier: {}) }

      include_examples "rejected at load", "verifier.delegate.name must name a standard Kitchen verifier"
    end

    context "with kitchen-inspec host settings" do
      let(:config) { config_with(verifier: { delegate: { name: "inspec", host: "10.0.0.1" } }) }

      include_examples "rejected at load", "verifier.delegate sets host: kitchen-inspec would check every node on that machine"
    end

    context "with an unknown node" do
      let(:config) { config_with(verifier: { delegate: { name: "shell" }, nodes: %w[node-a node-c] }) }

      include_examples "rejected at load", "name node-c, not declared in the topology (node-a, node-b)"
    end

    context "with a per-node transport override" do
      let(:config) do
        config_with(verifier: { delegate: { name: "shell" } },
          nodes: { "node-a" => {}, "node-b" => { transport: { name: "ssh" } } })
      end

      include_examples "rejected at load", "node(s) node-b use a per-node transport"
    end

    context "with a transport that accepts only custom endpoint types" do
      let(:config) do
        config_with(verifier: { delegate: { name: "shell" } }, kind: "fake", transport: { name: "mn_local" })
      end

      include_examples "rejected at load", "accepts no endpoint type standard verifiers can use (local, ssh)"
    end

    context "with a Native delegate" do
      let(:config) { config_with(verifier: { delegate: { name: "mn_fake" } }) }

      include_examples "rejected at load", "Kitchen::Verifier::MnFake is a Native verifier"
    end
  end
end
