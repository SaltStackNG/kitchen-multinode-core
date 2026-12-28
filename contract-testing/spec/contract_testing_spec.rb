# frozen_string_literal: true

RSpec.describe Kitchen::Multinode::ContractTesting do
  it "loads on top of Core" do
    expect(Kitchen::Multinode::ContractTesting::VERSION).to match(/\A\d+\.\d+\.\d+/)
    expect(defined?(Kitchen::Multinode::API)).to eq("constant")
  end
end
