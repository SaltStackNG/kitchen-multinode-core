# frozen_string_literal: true

require_relative "../support/kitchen_project"

# Stage 2: multi-node instances on unmodified Test Kitchen 4.3.0 with fake plugins.
RSpec.describe "Multi-node prototype on Test Kitchen", :integration do
  def native_config(topology: { nodes: { "node-a" => {}, "node-b" => {} } }, driver: {}, verifier: {}, suites: nil)
    {
      driver: { name: "mn_fake", topology: }.merge(driver),
      transport: { name: "mn_local" },
      provisioner: { name: "mn_fake" },
      verifier: { name: "mn_fake" }.merge(verifier),
      platforms: [{ name: "fake" }],
      suites: suites || [{ name: "pair" }],
    }
  end

  let(:instance) { "pair-fake" }
  let(:project) { KitchenProject.new(config) }

  after { project.cleanup unless ENV["KEEP_KITCHEN_PROJECTS"] }

  def expect_success(result)
    expect(result.success?).to be(true), result.output
  end

  context "with a Native driver and two nodes" do
    let(:config) { native_config }

    it "runs the standard lifecycle and stores the inventory in Kitchen state" do
      expect_success project.kitchen("create", instance)

      state = project.state(instance)
      inventory = Kitchen::Multinode::Inventory.from_h(state["multinode"])
      expect(inventory.instance).to eq(instance)
      expect(inventory.node_names).to contain_exactly("node-a", "node-b")
      expect(inventory.node("node-a")).to have_attributes(kind: "fake", platform: "fake")
      expect(state["mn_fake_resources"]).to all(start_with(project.stand_dir(instance)))

      expect_success project.kitchen("converge", instance)
      expect_success project.kitchen("verify", instance)
      expect(File.read(File.join(project.stand_dir(instance, "node-b"), "converged-node-b")).strip).to eq("node-b")

      expect_success project.kitchen("destroy", instance)
      expect(project.state(instance)).to be_nil
      expect(Dir.exist?(project.stand_dir(instance))).to be(false)
    end

    it "gives provisioner and verifier separate connections per node and closes all of them" do
      expect_success project.kitchen("test", instance)

      log = project.connection_log
      opens = log.select { |event, *| event == "open" }
      # converge + verify, two nodes each
      expect(opens.size).to eq(4)
      expect(opens.map { |_, id, _| id }.uniq.size).to eq(4)
      expect(opens.map(&:last).uniq.size).to eq(2)
      expect(log.count { |event, *| event == "close" }).to eq(opens.size)
    end
  end

  context "when create fails after the first node" do
    let(:config) { native_config(driver: { fail_on_node: "node-b" }) }

    it "keeps created resource IDs in state and destroy is repeatable" do
      result = project.kitchen("create", instance)
      expect(result.success?).to be(false)
      expect(result.output).to include("Create failed on instance <pair-fake>")
      # ActionFailed details go to the instance log, as for any Kitchen plugin.
      expect(project.instance_log(instance)).to include("simulated failure creating node-b")

      state = project.state(instance)
      expect(state.dig("multinode", "nodes").keys).to eq(["node-a"])
      expect(state["mn_fake_resources"].size).to eq(1)
      expect(state["last_error"]).to eq("Kitchen::ActionFailed")
      expect(Dir.exist?(project.stand_dir(instance, "node-a"))).to be(true)

      expect_success project.kitchen("destroy", instance)
      expect(Dir.exist?(project.stand_dir(instance))).to be(false)
      expect_success project.kitchen("destroy", instance)
    end
  end

  context "when the verifier raises" do
    let(:config) { native_config(verifier: { fail_on_node: "node-a" }) }

    it "fails the instance and still closes every connection" do
      expect_success project.kitchen("converge", instance)
      result = project.kitchen("verify", instance)
      expect(result.success?).to be(false)
      expect(result.output).to include("Verify failed on instance <pair-fake>")
      expect(project.instance_log(instance)).to include("simulated check failure on node-a")

      log = project.connection_log
      expect(log.count { |event, *| event == "close" }).to eq(log.count { |event, *| event == "open" })
      expect_success project.kitchen("destroy", instance)
    end
  end

  context "with errors detectable before create" do
    shared_examples "rejected before create" do |message|
      it "fails with diagnostics and creates no resources" do
        result = project.kitchen("create", instance)
        expect(result.success?).to be(false)
        expect(result.output).to include(message)
        expect(Dir.exist?(project.stand_dir(instance))).to be(false)
        expect(project.state(instance).to_h.dig("multinode", "nodes")).to be_nil
      end
    end

    context "with an unsupported API version" do
      let(:config) { native_config(driver: { api_version: 99 }) }

      include_examples "rejected before create", "implements multinode API 99"
    end

    context "with an empty topology" do
      let(:config) { native_config(topology: { nodes: {} }) }

      include_examples "rejected before create", "topology is invalid"
    end

    context "with an invalid node name" do
      let(:config) { native_config(topology: { nodes: { "Node_A" => {} } }) }

      include_examples "rejected before create", 'property name "Node_A"'
    end

    context "with a statically unavailable required capability" do
      let(:config) { native_config(driver: { requires: { lifecycle: { stop: true } } }) }

      include_examples "rejected before create",
        "lifecycle.stop required by driver.requires: unavailable (static capabilities)"
    end

    context "with a required capability the runtime probe cannot confirm" do
      let(:config) { native_config(driver: { requires: { lifecycle: { snapshot: true } } }) }

      include_examples "rejected before create",
        "lifecycle.snapshot required by driver.requires: unknown (runtime probe)"
    end

    context "with a node transport that publishes no capabilities" do
      let(:config) { native_config(topology: { nodes: { "node-a" => {}, "node-b" => { transport: { name: "dummy" } } } }) }

      include_examples "rejected before create", "node node-b: transport dummy publishes no capabilities"
    end

    context "with a node transport that accepts none of the driver endpoints" do
      let(:config) { native_config(topology: { nodes: { "node-a" => {}, "node-b" => { transport: { name: "exec" } } } }) }

      include_examples "rejected before create",
        "node node-b (kind fake): transport exec accepts local v1; driver offers local_dir v1"
    end
  end

  context "with a required capability confirmed by the runtime probe" do
    let(:config) do
      native_config(driver: { requires: { lifecycle: { snapshot: true } }, snapshot_probe: "available" })
    end

    it "creates the stand" do
      expect_success project.kitchen("create", instance)
      expect_success project.kitchen("destroy", instance)
    end
  end

  context "with lifecycle operations from the provisioner" do
    let(:config) do
      native_config(driver: { snapshot_probe: "available" }).tap do |c|
        c[:provisioner] = { name: "mn_fake", exercise_lifecycle: true }
      end
    end

    it "delegates to the driver and follows the refreshed inventory" do
      expect_success project.kitchen("converge", instance)

      inventory = Kitchen::Multinode::Inventory.from_h(project.state(instance)["multinode"])
      restored = inventory.node("node-b").endpoint("local_dir")["path"]
      expect(restored).to eq(project.stand_dir(instance, "node-b-restored-base"))
      expect(File.exist?(File.join(restored, "restored"))).to be(true)
      expect(File.exist?(File.join(project.stand_dir(instance, "node-a"), "rebooted"))).to be(true)

      expect_success project.kitchen("verify", instance)
      expect_success project.kitchen("destroy", instance)
      expect(Dir.exist?(restored)).to be(false)
    end
  end

  context "with a lifecycle operation the driver cannot confirm" do
    let(:config) do
      native_config.tap { |c| c[:provisioner] = { name: "mn_fake", exercise_lifecycle: true } }
    end

    it "fails converge without touching the nodes" do
      expect_success project.kitchen("create", instance)
      result = project.kitchen("converge", instance)
      expect(result.success?).to be(false)
      expect(project.instance_log(instance)).to include("lifecycle operation snapshot is not supported")
      expect(File.exist?(File.join(project.stand_dir(instance, "node-a"), "rebooted"))).to be(true)
      expect(Dir.exist?(project.stand_dir(instance, "snapshots"))).to be(false)
      expect_success project.kitchen("destroy", instance)
    end
  end

  context "with a Legacy driver and a multi-node topology" do
    let(:config) do
      {
        driver: { name: "dummy", topology: { nodes: { "a" => {}, "b" => {} } } },
        transport: { name: "exec" },
        provisioner: { name: "mn_fake" },
        verifier: { name: "mn_fake" },
        platforms: [{ name: "fake" }],
        suites: [{ name: "single" }],
      }
    end

    it "is rejected while Kitchen loads the configuration, explaining cause and fix" do
      %w[list create].each do |command|
        result = project.kitchen(command, *("single-fake" if command == "create"))
        expect(result.success?).to be(false)
        expect(result.output).to include("cannot run with driver Kitchen::Driver::Dummy in <single-fake>:")
        expect(result.output).to include("driver.topology declares 2 nodes, but this driver creates one node")
        expect(result.output).to include("(Legacy mode)")
        expect(result.output).to include("or remove driver.topology (or reduce it to one node) for this suite")
        expect(result.output).to include("every kitchen command fails until it is fixed")
      end
      expect(project.state("single-fake")).to be_nil
    end
  end

  context "with a Legacy driver" do
    let(:instance) { "single-fake" }
    let(:config) do
      {
        driver: { name: "dummy" },
        transport: { name: "exec" },
        provisioner: { name: "mn_fake" },
        verifier: { name: "mn_fake" },
        platforms: [{ name: "fake" }],
        suites: [{ name: "single" }],
      }
    end

    it "is detected automatically and keeps single-node behaviour" do
      expect_success project.kitchen("test", instance)
      expect(File.read(File.join(project.root, "converged-default")).strip).to eq("default")
      expect(project.state(instance)).to be_nil
    end
  end

  context "with two instances in parallel" do
    let(:config) do
      native_config(suites: [
        { name: "pair" },
        { name: "trio", driver: { topology: { nodes: { "node-a" => {}, "node-b" => {}, "node-c" => {} } } } },
      ])
    end

    it "keeps stands, state and cleanup isolated" do
      expect_success project.kitchen("converge", "-c", "2")

      expect(project.state("pair-fake").dig("multinode", "nodes").size).to eq(2)
      expect(project.state("trio-fake").dig("multinode", "nodes").size).to eq(3)
      expect(project.stand_dir("pair-fake")).not_to eq(project.stand_dir("trio-fake"))

      expect_success project.kitchen("destroy", "pair-fake")
      expect(Dir.exist?(project.stand_dir("pair-fake"))).to be(false)
      expect(File.exist?(File.join(project.stand_dir("trio-fake", "node-c"), "converged-node-c"))).to be(true)

      expect_success project.kitchen("destroy", "-c", "2")
    end
  end
end
