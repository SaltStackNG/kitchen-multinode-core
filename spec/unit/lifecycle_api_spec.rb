# frozen_string_literal: true

require_relative "../support/kitchen_instance"

RSpec.describe Kitchen::Multinode::LifecycleAPI do
  include KitchenInstanceHelper

  def setup_stand(snapshot_probe: "available")
    @instance = kitchen_instance(
      driver: { name: "mn_fake", topology: { nodes: { "node-a" => {}, "node-b" => {} } }, snapshot_probe: },
      transport: { name: "mn_local" }, provisioner: { name: "mn_fake" }, verifier: { name: "mn_fake" },
      platforms: [{ name: "fake" }], suites: [{ name: "pair" }]
    )
    @state = {}
    @instance.driver.create(@state)
    @context = Kitchen::Multinode::Context.new(@instance, @state)
    @context.lifecycle
  end

  after { @context&.connections&.close }

  it "reports support from static capabilities and the runtime probe" do
    lifecycle = setup_stand
    expect(lifecycle.supported?(:reboot)).to be(true)
    expect(lifecycle.supported?(:stop)).to be(false)
    expect(lifecycle.supported?(:snapshot)).to be(true)
    expect { lifecycle.supported?(:explode) }.to raise_error(ArgumentError)
  end

  it "probes a capability once per context" do
    lifecycle = setup_stand
    expect(@instance.driver).to receive(:probe_capabilities).once.and_call_original
    2.times { lifecycle.supported?(:snapshot) }
  end

  it "delegates to the driver and returns the affected nodes" do
    lifecycle = setup_stand
    expect(lifecycle.reboot("node-a", :"node-b")).to eq(%w[node-a node-b])
    %w[node-a node-b].each do |node|
      expect(File.exist?(File.join(@context.inventory.node(node).endpoint("local_dir")["path"], "rebooted"))).to be(true)
    end
  end

  it "refreshes the inventory and reconnects the node after the driver changes its endpoint" do
    lifecycle = setup_stand
    old_connection = @context.connection("node-b")
    lifecycle.snapshot("node-b", name: "base")
    lifecycle.restore("node-b", name: "base")

    expect(old_connection.instance_variable_get(:@closed)).to be(true)
    new_path = @context.inventory.node("node-b").endpoint("local_dir")["path"]
    expect(new_path).to end_with("node-b-restored-base")
    expect(@context.connection("node-b").instance_variable_get(:@options)[:root]).to eq(new_path)
  end

  it "rejects unsupported operations, including probes that cannot confirm" do
    lifecycle = setup_stand(snapshot_probe: "unknown")
    expect { lifecycle.stop("node-a") }.to raise_error(Kitchen::Multinode::CapabilityError, /stop is not supported/)
    expect { lifecycle.snapshot("node-a", name: "x") }.to raise_error(Kitchen::Multinode::CapabilityError, /snapshot/)
  end

  it "limits operations to nodes of the current instance" do
    lifecycle = setup_stand
    expect { lifecycle.reboot("node-a", "other-node") }
      .to raise_error(Kitchen::Multinode::ConfigurationError, /other-node not part of <pair-fake>/)
    expect { lifecycle.reboot }.to raise_error(ArgumentError, /at least one node/)
  end

  it "treats a declared but unimplemented operation as a contract violation" do
    lifecycle = setup_stand
    driver = @instance.driver
    driver.singleton_class.send(:undef_method, :reboot_node)
    expect { lifecycle.reboot("node-a") }
      .to raise_error(Kitchen::Multinode::ContractViolation, /declares lifecycle.reboot but does not implement reboot_node/)
  end

  it "validates snapshot names" do
    lifecycle = setup_stand
    expect { lifecycle.snapshot("node-a", name: "../etc") }
      .to raise_error(Kitchen::Multinode::ConfigurationError, /invalid snapshot name/)
  end
end
