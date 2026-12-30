# frozen_string_literal: true

require_relative "../support/kitchen_project"

# `kitchen exec` and `kitchen login` on Native multi-node instances (Kitchen::Multinode::InstanceCommands).
RSpec.describe "kitchen exec and kitchen login", :integration do
  def config_with(topology)
    {
      driver: { name: "mn_fake", topology: },
      transport: { name: "mn_local" },
      provisioner: { name: "mn_fake" },
      verifier: { name: "mn_fake" },
      platforms: [{ name: "fake" }],
      suites: [{ name: "pair" }],
    }
  end

  let(:instance) { "pair-fake" }
  let(:topology) { { controller: "node-a", nodes: { "node-a" => {}, "node-b" => {} } } }
  let(:project) { KitchenProject.new(config_with(topology)) }

  after { project.cleanup unless ENV["KEEP_KITCHEN_PROJECTS"] }

  def expect_success(result)
    expect(result.success?).to be(true), result.output
  end

  def marker?(node, name)
    File.exist?(File.join(project.stand_dir(instance, node), name))
  end

  context "with kitchen exec" do
    before { expect_success project.kitchen("create", instance) }

    it "runs the command on every node and closes every connection" do
      expect_success project.kitchen("exec", instance, "-c", "touch exec-marker")

      expect(marker?("node-a", "exec-marker")).to be(true)
      expect(marker?("node-b", "exec-marker")).to be(true)
      log = project.connection_log
      expect(log.count { |event, *| event == "open" }).to eq(2)
      expect(log.count { |event, *| event == "close" }).to eq(2)
    end

    it "runs the command only on the nodes named in KITCHEN_NODE" do
      expect_success project.kitchen("exec", instance, "-c", "touch exec-marker", env: { "KITCHEN_NODE" => "node-b" })

      expect(marker?("node-a", "exec-marker")).to be(false)
      expect(marker?("node-b", "exec-marker")).to be(true)
    end

    it "runs the command on all nodes and reports every failed node" do
      FileUtils.touch(File.join(project.stand_dir(instance, "node-a"), "only-a"))

      result = project.kitchen("exec", instance, "-c", "test -f only-a && touch exec-marker")

      expect(result.success?).to be(false)
      expect(result.output).to include("command failed on 1 node(s) of <pair-fake>", "node node-b:")
      expect(result.output).not_to include("node node-a:")
      expect(marker?("node-a", "exec-marker")).to be(true)
      log = project.connection_log
      expect(log.count { |event, *| event == "close" }).to eq(log.count { |event, *| event == "open" })
    end

    it "rejects a node that is not part of the instance before running anything" do
      result = project.kitchen("exec", instance, "-c", "touch exec-marker", env: { "KITCHEN_NODE" => "node-a,node-c" })

      expect(result.success?).to be(false)
      expect(result.output).to include("KITCHEN_NODE names node-c, not part of <pair-fake>; nodes: node-a, node-b")
      expect(marker?("node-a", "exec-marker")).to be(false)
    end
  end

  it "explains that a Native instance must be created before kitchen exec" do
    result = project.kitchen("exec", instance, "-c", "true")

    expect(result.success?).to be(false)
    expect(result.output).to include("has no inventory in Kitchen state")
  end

  context "with kitchen login" do
    before { expect_success project.kitchen("create", instance) }

    it "opens the controller node by default" do
      result = project.kitchen("login", instance)

      expect_success result
      expect(result.output).to include(project.stand_dir(instance, "node-a"))
    end

    it "opens the node named in KITCHEN_NODE" do
      result = project.kitchen("login", instance, env: { "KITCHEN_NODE" => "node-b" })

      expect_success result
      expect(result.output).to include(project.stand_dir(instance, "node-b"))
    end

    it "refuses more than one node" do
      result = project.kitchen("login", instance, env: { "KITCHEN_NODE" => "node-a,node-b" })

      expect(result.success?).to be(false)
      expect(result.output).to include("kitchen login opens one node; KITCHEN_NODE names node-a, node-b")
    end

    context "without a controller" do
      let(:topology) { { nodes: { "node-a" => {}, "node-b" => {} } } }

      it "asks for KITCHEN_NODE" do
        result = project.kitchen("login", instance)

        expect(result.success?).to be(false)
        expect(result.output).to include("has nodes node-a, node-b and no controller; " \
                                         "choose one with KITCHEN_NODE=<node> kitchen login pair-fake")
      end
    end
  end

  it "refuses kitchen login before create" do
    result = project.kitchen("login", instance)

    expect(result.success?).to be(false)
    expect(result.output).to include("has not yet been created")
  end

  context "with a Legacy driver" do
    let(:project) do
      KitchenProject.new(
        driver: { name: "dummy" },
        transport: { name: "exec" },
        provisioner: { name: "dummy" },
        verifier: { name: "dummy" },
        platforms: [{ name: "local" }],
        suites: [{ name: "single" }]
      )
    end

    it "keeps Kitchen's kitchen exec" do
      expect_success project.kitchen("create", "single-local")
      result = project.kitchen("exec", "single-local", "-c", "touch legacy-marker")

      expect_success result
      expect(result.output).not_to include("Execute command on node")
      expect(File.exist?(File.join(project.root, "legacy-marker"))).to be(true)
    end
  end
end
