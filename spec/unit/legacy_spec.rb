# frozen_string_literal: true

require "kitchen/transport/ssh"
require_relative "../support/kitchen_instance"
require "kitchen/transport/exec"
require "kitchen/transport/dummy"

RSpec.describe Kitchen::Multinode::Legacy do
  it "knows verified capabilities of standard transports" do
    ssh = described_class.transport_capabilities(Kitchen::Transport::Ssh)
    expect(ssh.accepts).to eq("ssh" => [1])
    expect(ssh.operations).to eq(%w[execute upload download])
    expect(described_class.transport_capabilities(Kitchen::Transport::Exec).operations).to eq(%w[execute upload])
  end

  it "attributes nothing to unlisted transports" do
    expect(described_class.transport_capabilities(Kitchen::Transport::Dummy)).to be_nil
  end

  it "attributes nothing outside the verified Kitchen versions" do
    stub_const("Kitchen::VERSION", "5.0.0")
    expect(described_class.transport_capabilities(Kitchen::Transport::Ssh)).to be_nil
  end
end

RSpec.describe Kitchen::Multinode::Legacy, ".check!" do
  include KitchenInstanceHelper

  before { require "kitchen/provisioner/mn_fake" }

  let(:instance) do
    kitchen_instance(driver: { name: "dummy" }, transport: { name: "exec" }, provisioner: { name: "mn_fake" },
                     verifier: { name: "mn_fake" }, platforms: [{ name: "fake" }], suites: [{ name: "single" }])
  end

  def plugin_requiring(requires)
    requirements = Kitchen::Multinode::Requirements.parse(requires, source: "provisioner fake")
    instance_double(Kitchen::Provisioner::MnFake, multinode_requirements: requirements, class: Kitchen::Provisioner::Base)
  end

  it "accepts what a Legacy driver and the Kitchen transport contract guarantee" do
    expect(described_class.check!(instance, plugin_requiring(topology: { single_node: true },
                                                             operations: %w[execute upload]))).to be_nil
  end

  it "rejects capabilities a Legacy driver does not confirm and unconfirmed transport operations" do
    plugin = plugin_requiring(lifecycle: { reboot: true }, operations: %w[download])
    allow(plugin).to receive(:multinode_plugin_type).and_return("provisioner")
    expect { described_class.check!(instance, plugin) }.to raise_error(Kitchen::Multinode::ConfigurationError) { |e|
      expect(e.message).to include("cannot run with driver Kitchen::Driver::Dummy in <single-fake>:")
      expect(e.message).to include("lifecycle.reboot required by provisioner fake: not confirmed by this driver")
      expect(e.message).to include("operation download required by provisioner fake: not confirmed for transport Kitchen::Transport::Exec")
      expect(e.message).to include("does not implement the kitchen-multinode-core contract (Legacy mode)")
      expect(e.message).to include("confirms the required capabilities, or a provisioner that does not require them")
      expect(e.message).to include("use a transport that supports download, or a provisioner that does not require it")
      expect(e.message).to include("every kitchen command fails until it is fixed")
      expect(e.message).not_to include("driver.topology")
    }
  end
end
