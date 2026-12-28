# frozen_string_literal: true

require "json"
require "json_schemer"

RSpec.describe Kitchen::Multinode::Schema do
  Kitchen::Multinode::Schema::FILES.each do |name, file|
    it "ships #{file} as a valid JSON Schema with a versioned $id" do
      document = JSON.parse(File.read(File.join(described_class::DIR, file)))
      expect(JSONSchemer.valid_schema?(document)).to be(true)
      expect(document["$id"]).to start_with("urn:kitchen-multinode:schema:")
      expect(document["$id"]).to end_with(":v1")
    end
  end

  it "includes the schemas in the gem" do
    spec = Gem::Specification.load(File.expand_path("../../kitchen-multinode-core.gemspec", __dir__))
    expect(spec.files).to include(*described_class::FILES.values.map { |f| "schemas/#{f}" })
  end

  it "accepts symbol keys from Kitchen config" do
    expect(described_class.errors("topology.v1", nodes: { "a" => nil })).to eq([])
  end

  it "rejects unknown schema names" do
    expect { described_class.errors("nope.v1", {}) }.to raise_error(ArgumentError, /unknown schema/)
  end
end
