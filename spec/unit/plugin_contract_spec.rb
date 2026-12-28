# frozen_string_literal: true

require "kitchen/transport/exec"

RSpec.describe "Plugin contract" do
  let(:caps_path) { File.expand_path("../fixtures/prototype/plugins/kitchen/transport/mn_local_capabilities.yml", __dir__) }
  let(:native_transport) do
    path = caps_path
    Class.new(Kitchen::Transport::Base) do
      include Kitchen::Multinode::Mixins::Transport

      multinode_api_version 1
      multinode_capabilities_path path

      def self.name = "Kitchen::Transport::Fake"
    end
  end

  describe Kitchen::Multinode::API do
    it "detects Native plugins by their declared contract version" do
      expect(described_class.mode(native_transport.new)).to eq(:native)
    end

    it "treats plugins without a declaration as Legacy" do
      expect(described_class.mode(Kitchen::Transport::Exec.new)).to eq(:legacy)
      expect(described_class.mode(Class.new(Kitchen::Transport::Base) { include Kitchen::Multinode::Mixins::Transport }.new))
        .to eq(:legacy)
    end

    it "rejects unsupported contract versions with diagnostics" do
      plugin = Class.new(native_transport) { multinode_api_version 2 }.new
      expect { described_class.check!(plugin) }
        .to raise_error(Kitchen::Multinode::IncompatibleAPIError, /implements multinode API 2; .* supports \[1\]/)
    end
  end

  describe Kitchen::Multinode::Mixins::Plugin do
    it "inherits declarations and lets subclasses override them" do
      child = Class.new(native_transport)
      expect(child.multinode_api_version).to eq(1)
      expect(child.multinode_capabilities_path).to eq(caps_path)
      expect(Class.new(child) { multinode_api_version 7 }.multinode_api_version).to eq(7)
      expect(native_transport.multinode_api_version).to eq(1)
    end

    it "loads and caches the shipped capabilities for the plugin type" do
      plugin = native_transport.new
      expect(plugin.multinode_capabilities.accepts).to eq("local_dir" => [1])
      expect(plugin.multinode_capabilities).to equal(plugin.multinode_capabilities)
      expect(plugin.validate_endpoint("local_dir", {})).to eq([])
    end

    it "reports a capabilities file of the wrong plugin type as a contract violation" do
      path = caps_path
      provisioner = Class.new(Kitchen::Provisioner::Base) do
        include Kitchen::Multinode::Mixins::Provisioner

        multinode_api_version 1
        multinode_capabilities_path path
      end
      expect { provisioner.new.multinode_requirements }
        .to raise_error(Kitchen::Multinode::ContractViolation, /expected "provisioner"/)
    end
  end

  describe Kitchen::Multinode::Mixins::Driver do
    let(:driver_class) { Class.new(Kitchen::Driver::Base) { include Kitchen::Multinode::Mixins::Driver } }

    it "adds topology and requires to the driver configuration" do
      driver = driver_class.new
      expect(driver.send(:config).to_hash).to include(topology: nil, requires: nil)
    end

    it "confirms nothing by default in the runtime probe" do
      expect(driver_class.new.probe_capabilities(["lifecycle.snapshot"])).to eq("lifecycle.snapshot" => "unknown")
      expect(driver_class.new.validate_topology(nil)).to eq([])
    end
  end
end
