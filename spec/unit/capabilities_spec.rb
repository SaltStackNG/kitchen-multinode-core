# frozen_string_literal: true

require "tmpdir"

RSpec.describe Kitchen::Multinode::Capabilities do
  let(:driver_data) do
    {
      schema_version: 1,
      plugin_type: "driver",
      compute: { kinds: %w[vm system_container], default_kind: "vm", mixed: true },
      topology: { single_node: true, multi_node: true, mixed_platforms: false },
      lifecycle: { reboot: true, snapshot: "probe", restore: "probe" },
      access: { vm: { ssh: [1] }, system_container: { ssh: [1], lxc_exec: [1] } },
    }
  end
  let(:ssh_transport) do
    Kitchen::Multinode::Capabilities.from_h({ schema_version: 1, plugin_type: "transport", accepts: { ssh: [1] },
                             operations: %w[execute upload download] }, plugin_type: "transport")
  end
  let(:driver) { Kitchen::Multinode::Capabilities.from_h(driver_data, plugin_type: "driver") }

  describe ".load" do
    it "loads a shipped capabilities.yml" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "capabilities.yml")
        File.write(path, YAML.dump(Kitchen::Multinode::Schema.plain(driver_data)))
        expect(Kitchen::Multinode::Capabilities.load(path, plugin_type: "driver").default_kind).to eq("vm")
      end
    end

    it "treats a missing path or file as a contract violation" do
      expect { Kitchen::Multinode::Capabilities.load(nil, plugin_type: "driver", plugin: "Fake") }
        .to raise_error(Kitchen::Multinode::ContractViolation, /Fake declares no multinode_capabilities_path/)
      expect { Kitchen::Multinode::Capabilities.load("/nonexistent/capabilities.yml", plugin_type: "driver") }
        .to raise_error(Kitchen::Multinode::ContractViolation, /not found/)
    end
  end

  describe ".from_h" do
    it "rejects a plugin_type mismatch" do
      expect { Kitchen::Multinode::Capabilities.from_h(driver_data, plugin_type: "transport") }
        .to raise_error(Kitchen::Multinode::ContractViolation, /expected "transport"/)
    end

    it "rejects sections that do not belong to the plugin type" do
      expect { Kitchen::Multinode::Capabilities.from_h(driver_data.merge(operations: ["execute"]), plugin_type: "driver") }
        .to raise_error(Kitchen::Multinode::ContractViolation, /operations/)
    end

    it "requires default_kind with compute kinds and a driver access section" do
      data = driver_data.merge(compute: { kinds: ["vm"] })
      expect { Kitchen::Multinode::Capabilities.from_h(data, plugin_type: "driver") }
        .to raise_error(Kitchen::Multinode::ContractViolation, /default_kind/)
      expect { Kitchen::Multinode::Capabilities.from_h(driver_data.except(:access), plugin_type: "driver") }
        .to raise_error(Kitchen::Multinode::ContractViolation, /access/)
    end

    it "rejects flag values other than true, false and probe" do
      data = driver_data.merge(lifecycle: { reboot: "yes" })
      expect { Kitchen::Multinode::Capabilities.from_h(data, plugin_type: "driver") }
        .to raise_error(Kitchen::Multinode::ContractViolation, %r{/lifecycle/reboot})
    end

    it "is a Kitchen::ClientError because the plugin, not the user, is at fault" do
      expect { Kitchen::Multinode::Capabilities.from_h({}, plugin_type: "driver") }.to raise_error(Kitchen::ClientError)
    end

    it "parses provisioner requirements" do
      caps = Kitchen::Multinode::Capabilities.from_h({ schema_version: 1, plugin_type: "provisioner",
                                      requires: { operations: ["upload"] } }, plugin_type: "provisioner")
      expect(caps.requirements(source: "provisioner salt").operations.map(&:member)).to eq(["upload"])
    end
  end

  describe Kitchen::Multinode::Capabilities::Matcher do
    let(:topology) do
      Kitchen::Multinode::Topology.normalize({ nodes: { "a" => nil, "b" => { kind: "system_container" } } },
        platform: "debian-13")
    end
    let(:probe_calls) { [] }
    let(:probe_results) { {} }
    let(:probe) { ->(paths) { probe_calls << paths; probe_results } }
    let(:transports) { { "a" => ["ssh", ssh_transport], "b" => ["ssh", ssh_transport] } }

    def check(requires: {}, transports: self.transports)
      requirements = Kitchen::Multinode::Requirements.derive(topology)
        .merge(Kitchen::Multinode::Requirements.parse(requires, source: "driver.requires"))
      described_class.check!(requirements:, topology:, driver:, probe:, transports:)
    end

    it "passes when static capabilities and endpoints match, without probing" do
      expect(check).to be(true)
      expect(probe_calls).to eq([])
    end

    it "rejects unavailable static capabilities before create, naming the source" do
      expect { check(requires: { topology: { mixed_platforms: true }, storage: { additional_disks: true } }) }
        .to raise_error(Kitchen::Multinode::CapabilityError) { |e|
          expect(e.message).to include("topology.mixed_platforms required by driver.requires: unavailable (static capabilities)")
          expect(e.message).to include("storage.additional_disks required by driver.requires: unavailable")
        }
    end

    it "probes only capabilities declared as probe, once" do
      probe_results.merge!("lifecycle.snapshot" => "available", "lifecycle.restore" => :available)
      expect(check(requires: { lifecycle: { snapshot: true, restore: true, reboot: true } })).to be(true)
      expect(probe_calls).to eq([%w[lifecycle.snapshot lifecycle.restore]])
    end

    it "treats unknown, unavailable and missing probe results as errors" do
      probe_results.merge!("lifecycle.snapshot" => "unknown", "lifecycle.restore" => "unavailable")
      expect { check(requires: { lifecycle: { snapshot: true, restore: true } }) }
        .to raise_error(Kitchen::Multinode::CapabilityError) { |e|
          expect(e.message).to include("lifecycle.snapshot required by driver.requires: unknown (runtime probe)")
          expect(e.message).to include("lifecycle.restore required by driver.requires: unavailable (runtime probe)")
        }
      probe_results.clear
      expect { check(requires: { lifecycle: { snapshot: true } }) }
        .to raise_error(Kitchen::Multinode::CapabilityError, /snapshot.*unknown \(runtime probe\)/)
    end

    it "treats an invalid probe result as a contract violation" do
      probe_results["lifecycle.snapshot"] = "maybe"
      expect { check(requires: { lifecycle: { snapshot: true } }) }
        .to raise_error(Kitchen::Multinode::ContractViolation, /"maybe"/)
    end

    it "rejects a kind the driver does not support" do
      topology = Kitchen::Multinode::Topology.normalize({ nodes: { "a" => { kind: "container" } } }, platform: "x")
      requirements = Kitchen::Multinode::Requirements.derive(topology)
      expect do
        described_class.check!(requirements:, topology:, driver:, probe:, transports: { "a" => ["ssh", ssh_transport] })
      end.to raise_error(Kitchen::Multinode::CapabilityError, /compute.kinds\[container\] required by topology/)
    end

    it "rejects a transport that accepts none of the endpoints the driver offers" do
      exec = Kitchen::Multinode::Capabilities.from_h({ schema_version: 1, plugin_type: "transport", accepts: { kubernetes_exec: [1] },
                                      operations: ["execute"] }, plugin_type: "transport")
      expect { check(transports: transports.merge("b" => ["kubernetes_exec", exec])) }
        .to raise_error(Kitchen::Multinode::EndpointError,
          /node b \(kind system_container\): transport kubernetes_exec accepts kubernetes_exec v1; driver offers ssh v1, lxc_exec v1/)
    end

    it "rejects incompatible endpoint schema versions" do
      ssh2 = Kitchen::Multinode::Capabilities.from_h({ schema_version: 1, plugin_type: "transport", accepts: { ssh: [2] },
                                      operations: ["execute"] }, plugin_type: "transport")
      expect { check(transports: { "a" => ["ssh", ssh2], "b" => ["ssh", ssh_transport] }) }
        .to raise_error(Kitchen::Multinode::EndpointError, /node a \(kind vm\)/)
    end

    it "treats a transport without capabilities as unknown compatibility" do
      expect { check(transports: transports.merge("a" => ["ssh", nil])) }
        .to raise_error(Kitchen::Multinode::EndpointError, /transport ssh publishes no capabilities; compatibility is unknown/)
    end

    it "rejects operations the node transport does not support" do
      limited = Kitchen::Multinode::Capabilities.from_h({ schema_version: 1, plugin_type: "transport", accepts: { ssh: [1] },
                                         operations: ["execute"] }, plugin_type: "transport")
      expect { check(requires: { operations: %w[execute download] }, transports: transports.merge("b" => ["ssh", limited])) }
        .to raise_error(Kitchen::Multinode::EndpointError,
          /node b: transport ssh does not support operation download required by driver.requires/)
    end

    it "reports capability and endpoint problems together" do
      expect { check(requires: { network: { isolation: true } }, transports: transports.merge("a" => ["ssh", nil])) }
        .to raise_error(Kitchen::Multinode::CapabilityError) { |e|
          expect(e.message).to include("network.isolation").and include("node a")
        }
    end
  end
end
