# frozen_string_literal: true

RSpec.describe Kitchen::Multinode do
  it "has a gem version" do
    expect(Kitchen::Multinode::VERSION).to match(/\A\d+\.\d+\.\d+/)
  end

  it "runs on the minimum supported Test Kitchen" do
    expect(Gem::Version.new(Kitchen::VERSION))
      .to be >= Gem::Version.new(Kitchen::Multinode::MINIMUM_KITCHEN_VERSION)
  end

  describe Kitchen::Multinode::API do
    it "supports contract version 1" do
      expect(described_class.supported?(1)).to be(true)
    end

    it "rejects unknown contract versions" do
      expect(described_class.supported?(2)).to be(false)
      expect(described_class.supported?("1")).to be(false)
    end
  end

  describe "errors" do
    it "integrates configuration errors into Kitchen::UserError" do
      expect(Kitchen::Multinode::TopologyError.ancestors).to include(Kitchen::UserError)
      expect(Kitchen::Multinode::CapabilityError.ancestors).to include(Kitchen::UserError)
    end

    it "integrates contract violations into Kitchen::ClientError" do
      expect(Kitchen::Multinode::InventoryError.ancestors).to include(Kitchen::ClientError)
    end
  end
end
