# frozen_string_literal: true

require "kitchen/transport/ssh"
require "kitchen/transport/exec"
require "kitchen/transport/dummy"

RSpec.describe Kitchen::Multinode::Legacy do
  it "knows verified capabilities of standard transports" do
    ssh = described_class.transport_capabilities(Kitchen::Transport::Ssh)
    expect(ssh.accepts).to eq("ssh" => [1])
    expect(ssh.operations).to eq(%w[execute upload download])
    expect(described_class.transport_capabilities(Kitchen::Transport::Exec).operations).to eq(%w[execute upload])
  end

  it "attributes nothing to unlisted transports" do
    expect(described_class.transport_capabilities(Kitchen::Transport::Dummy)).to be_nil
  end

  it "attributes nothing outside the verified Kitchen versions" do
    stub_const("Kitchen::VERSION", "5.0.0")
    expect(described_class.transport_capabilities(Kitchen::Transport::Ssh)).to be_nil
  end
end
