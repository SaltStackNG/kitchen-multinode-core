# frozen_string_literal: true

# The plugin under test lives outside this project; its path comes from MN_PLUGIN_PATH.
$LOAD_PATH.unshift(ENV.fetch("MN_PLUGIN_PATH"))

require "kitchen/multinode/contract_testing/rspec"
require "kitchen/driver/mn_fake"

RSpec.describe Kitchen::Driver::MnFake do
  it "loads Core and the SDK as installed gems" do
    expect(Gem.loaded_specs.keys).to include("kitchen-multinode-core", "kitchen-multinode-contract-testing")
  end

  it_behaves_like "a kitchen-multinode plugin"
  it_behaves_like "a kitchen-multinode driver lifecycle" do
    let(:kitchen_config) do
      {
        driver: { name: "mn_fake", topology: { nodes: { "a" => {}, "b" => {} } } },
        transport: { name: "mn_local" },
        provisioner: { name: "mn_fake" },
        verifier: { name: "mn_fake" },
        platforms: [{ name: "fake" }],
        suites: [{ name: "external" }],
      }
    end
  end
end
