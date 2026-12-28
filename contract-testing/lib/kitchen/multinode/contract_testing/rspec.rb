# frozen_string_literal: true

require "rspec/core"
require "rspec/expectations"
require "kitchen/multinode/contract_testing"

# RSpec shared examples for Native kitchen-multinode-core plugins.
#
#   require "kitchen/multinode/contract_testing/rspec"
#
#   RSpec.describe Kitchen::Driver::Example do
#     it_behaves_like "a kitchen-multinode plugin"            # static contract, any plugin type
#     # or: it_behaves_like "a kitchen-multinode plugin", Kitchen::Driver::Example
#     it_behaves_like "a kitchen-multinode driver lifecycle"  # live create/destroy, drivers only
#   end
#
# Optional lets:
#   plugin_config     config passed to the plugin constructor (default: {})
#   sample_endpoints  { type => endpoint } for transports with custom endpoint types
#   kitchen_config    kitchen.yml hash for the live driver lifecycle examples (required there);
#                     its driver must declare a topology with at least two nodes
RSpec.shared_examples "a kitchen-multinode plugin" do |klass = nil|
  checks = Kitchen::Multinode::ContractTesting::Checks
  target = klass || described_class
  unless target.is_a?(Class)
    raise ArgumentError, "pass the plugin class: it_behaves_like \"a kitchen-multinode plugin\", MyPlugin"
  end

  let(:contract_checks) do
    config = respond_to?(:plugin_config) ? plugin_config : {}
    options = respond_to?(:sample_endpoints) ? { sample_endpoints: } : {}
    checks.for(target, config:, **options)
  end

  checks.for(target).rules.each do |rule|
    it "satisfies contract rule #{rule}" do
      violations = contract_checks.violations(rule)
      expect(violations).to be_empty, -> { "contract violations:\n  - #{violations.map(&:to_s).join("\n  - ")}" }
    end
  end
end

RSpec.shared_examples "a kitchen-multinode driver lifecycle" do
  def contract_project(config)
    project = Kitchen::Multinode::ContractTesting::KitchenProject.new(config)
    (@contract_projects ||= []) << project
    project
  end

  after { Array(@contract_projects).each(&:cleanup) }

  def contract_with_stand(config = kitchen_config)
    instance = contract_project(config).instance
    state = {}
    yield instance, state
  ensure
    instance&.driver&.destroy(state) if state
  end

  it "creates every topology node and publishes a valid, complete inventory" do
    contract_with_stand do |instance, state|
      topology = instance.driver.multinode_topology
      expect(topology.size).to be >= 2, "kitchen_config must declare a topology with at least two nodes"

      instance.driver.create(state)
      inventory = Kitchen::Multinode::Inventory.from_state(state)
      expect(inventory).not_to be_nil, "create must store the inventory in state (Inventory#store)"
      expect(inventory.instance).to eq(instance.name)
      expect(inventory.missing_nodes(topology)).to eq([])
      inventory.validate_against!(topology)
      expect(state.to_s).not_to match(/-----BEGIN [A-Z ]*PRIVATE KEY-----/)
    end
  end

  it "keeps Kitchen state YAML-safe" do
    contract_with_stand do |instance, state|
      instance.driver.create(state)
      dumped = YAML.dump(Kitchen::Util.stringified_hash(state))
      expect { YAML.safe_load(dumped) }.not_to raise_error
    end
  end

  it "destroys idempotently, also without a prior create" do
    contract_with_stand do |instance, state|
      expect { instance.driver.destroy({}) }.not_to raise_error
      instance.driver.create(state)
      instance.driver.destroy(state)
      expect { instance.driver.destroy(state) }.not_to raise_error
    end
  end

  it "rejects an invalid topology before creating resources" do
    driver_config = kitchen_config.fetch(:driver).merge(topology: { nodes: {} })
    contract_with_stand(kitchen_config.merge(driver: driver_config)) do |instance, state|
      expect { instance.driver.create(state) }.to raise_error(Kitchen::Multinode::ConfigurationError)
      expect(state[Kitchen::Multinode::Inventory::STATE_KEY]).to be_nil
    end
  end
end
