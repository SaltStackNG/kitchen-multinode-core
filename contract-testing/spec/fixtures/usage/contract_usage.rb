# frozen_string_literal: true

# Loaded by shared_examples_spec.rb in a child rspec process: applies the SDK shared
# examples to conforming and intentionally broken plugins.
require "kitchen/multinode/contract_testing/rspec"
require "kitchen/driver/mn_fake"
require "kitchen/transport/mn_local"
require "kitchen/provisioner/mn_fake"
require "kitchen/verifier/mn_fake"
require "kitchen/driver/broken_driver"
require "kitchen/transport/broken_transport"

RSpec.describe Kitchen::Driver::MnFake do
  it_behaves_like "a kitchen-multinode plugin"
  it_behaves_like "a kitchen-multinode driver lifecycle" do
    let(:kitchen_config) do
      {
        driver: { name: "mn_fake", topology: { nodes: { "node-a" => {}, "node-b" => {} } } },
        transport: { name: "mn_local" },
        provisioner: { name: "mn_fake" },
        verifier: { name: "mn_fake" },
        platforms: [{ name: "fake" }],
        suites: [{ name: "contract" }],
      }
    end
  end
end

RSpec.describe Kitchen::Transport::MnLocal do
  let(:sample_endpoints) { { local_dir: { path: "/srv/node" } } }

  it_behaves_like "a kitchen-multinode plugin"
end

RSpec.describe Kitchen::Provisioner::MnFake do
  it_behaves_like "a kitchen-multinode plugin"
end

RSpec.describe "fake verifier passed explicitly" do
  it_behaves_like "a kitchen-multinode plugin", Kitchen::Verifier::MnFake
end

RSpec.describe Kitchen::Driver::BrokenDriver do
  it_behaves_like "a kitchen-multinode plugin"
end

RSpec.describe Kitchen::Transport::BrokenTransport do
  let(:sample_endpoints) { { telnet: { host: "h" } } }

  it_behaves_like "a kitchen-multinode plugin"
end
