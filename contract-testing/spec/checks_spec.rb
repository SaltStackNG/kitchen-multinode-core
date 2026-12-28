# frozen_string_literal: true

require "kitchen/driver/mn_fake"
require "kitchen/transport/mn_local"
require "kitchen/provisioner/mn_fake"
require "kitchen/verifier/mn_fake"
require "kitchen/driver/broken_driver"
require "kitchen/transport/broken_transport"
require "kitchen/provisioner/broken_provisioner"

RSpec.describe Kitchen::Multinode::ContractTesting::Checks do
  def rules_violated(checks)
    checks.violations.map(&:rule).uniq.sort
  end

  describe "conforming plugins" do
    {
      "driver" => [Kitchen::Driver::MnFake, {}],
      "transport" => [Kitchen::Transport::MnLocal, { sample_endpoints: { local_dir: { path: "/srv/node" } } }],
      "provisioner" => [Kitchen::Provisioner::MnFake, {}],
      "verifier" => [Kitchen::Verifier::MnFake, {}],
    }.each do |type, (klass, options)|
      it "finds no violations in the fake #{type}" do
        checks = described_class.for(klass, **options)
        expect(checks.plugin_type).to eq(type)
        expect(checks.violations.map(&:to_s)).to eq([])
        expect(checks).to be_valid
      end
    end
  end

  describe "intentionally broken plugins" do
    it "detects every driver violation" do
      checks = described_class.for(Kitchen::Driver::BrokenDriver)
      expect(rules_violated(checks)).to eq(%i[access api_version lifecycle_methods probe topology_validation])
      messages = checks.violations.map(&:to_s)
      expect(messages).to include("api_version: declares multinode API 2; installed Core supports [1]")
      expect(messages).to include("lifecycle_methods: declares lifecycle.snapshot but does not implement snapshot_node")
      expect(messages).to include("lifecycle_methods: reboot_node must accept 2 arguments, accepts 1")
      expect(messages).to include(a_string_matching(/probe: probe_capabilities returned "maybe" for lifecycle.stop/))
      expect(messages).to include(a_string_matching(/topology_validation: validate_topology must return an Array of String problems, got "looks fine"/))
      expect(messages).to include("access: kind container publishes no endpoints in access, so its nodes are unreachable")
    end

    it "detects every transport violation" do
      checks = described_class.for(Kitchen::Transport::BrokenTransport, sample_endpoints: { telnet: { host: "h" } })
      messages = checks.violations.map(&:to_s)
      expect(rules_violated(checks)).to eq(%i[connection_for endpoint_validation])
      expect(messages).to include("connection_for: accepts telnet v1, which has no Core endpoint adapter; implement connection_for")
      expect(messages).to include("connection_for: accepts ssh v3, which has no Core endpoint adapter; implement connection_for")
      expect(messages).to include("endpoint_validation: validate_endpoint must return an Array of String problems, got nil")
    end

    it "asks for sample endpoints of custom types" do
      messages = described_class.for(Kitchen::Transport::BrokenTransport).violations(:endpoint_validation).map(&:to_s)
      expect(messages).to include("endpoint_validation: no sample endpoint for accepted type telnet; pass sample_endpoints")
    end

    it "detects a missing capabilities declaration" do
      expect(described_class.for(Kitchen::Transport::BrokenTransportNoCapabilities).violations(:capabilities).map(&:to_s))
        .to eq(["capabilities: declares no multinode_capabilities_path"])
    end

    it "detects a missing mixin and a capabilities file of another plugin type" do
      checks = described_class.for(Kitchen::Provisioner::BrokenProvisioner)
      messages = checks.violations.map(&:to_s)
      expect(messages).to include("mixin: does not include Kitchen::Multinode::Mixins::Provisioner")
      expect(messages).to include(a_string_matching(/capabilities: .*declares plugin_type "verifier", expected "provisioner"/))
      expect(rules_violated(checks)).to include(:requirements)
    end
  end

  it "rejects classes that are not Kitchen plugins and unknown rules" do
    expect { described_class.for(String) }.to raise_error(ArgumentError, /not a Kitchen driver/)
    expect { described_class.for(Kitchen::Driver::MnFake).violations(:nope) }.to raise_error(ArgumentError, /unknown rule nope/)
  end
end
