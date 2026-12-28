# frozen_string_literal: true

require "tmpdir"

RSpec.describe Kitchen::Multinode::SecretRef do
  around { |ex| Dir.mktmpdir { |dir| @dir = dir; ex.run } }

  let(:file) { File.join(@dir, "secret").tap { |f| File.write(f, "s3cret\n") } }

  it "resolves file references to a path or to the content" do
    expect(described_class.path(file)).to eq(file)
    expect(described_class.path("file:#{file}")).to eq(file)
    expect(described_class.value("file:#{file}")).to eq("s3cret")
  end

  it "resolves environment references to the value" do
    ENV["MN_SPEC_SECRET"] = "from-env"
    expect(described_class.value("env:MN_SPEC_SECRET")).to eq("from-env")
  ensure
    ENV.delete("MN_SPEC_SECRET")
  end

  it "rejects unsupported, missing and non-file references without exposing values" do
    expect { described_class.value("vault:kv/x") }.to raise_error(Kitchen::Multinode::ConfigurationError, /unsupported/)
    expect { described_class.value("env:MN_SPEC_UNSET_VAR") }.to raise_error(Kitchen::Multinode::ConfigurationError, /not set/)
    expect { described_class.path("/nonexistent/key") }.to raise_error(Kitchen::Multinode::ConfigurationError, /does not exist/)
    expect { described_class.path("env:HOME") }.to raise_error(Kitchen::Multinode::ConfigurationError, /must point to a file/)
  end
end
