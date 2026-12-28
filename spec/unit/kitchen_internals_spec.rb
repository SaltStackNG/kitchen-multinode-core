# frozen_string_literal: true

require "kitchen/transport/ssh"

# Pins Test Kitchen internals the stage 2 prototype relies on. A failure here means
# the supported Kitchen version changed behaviour Core depends on.
RSpec.describe "Test Kitchen internals used by Core" do
  it "keeps the original transport config in @provided_config" do
    original = { name: "ssh", username: "kitchen", port: 2222 }
    transport = Kitchen::Transport::Ssh.new(original.dup)

    expect(transport.instance_variable_get(:@provided_config)).to eq(original)
  end

  it "writes plugin defaults into the hash passed to the constructor" do
    # Core must therefore pass a copy when it builds per-node plugins.
    config = { name: "ssh" }
    Kitchen::Transport::Ssh.new(config)

    expect(config).to include(:connection_retries)
  end

  it "symbolizes nested state keys read back from YAML" do
    expect(Kitchen::Util.symbolized_hash("multinode" => { "nodes" => { "a" => { "id" => "x" } } }))
      .to eq(multinode: { nodes: { a: { id: "x" } } })
  end

  it "exposes the SSH password in Connection#inspect (Core never inspects connections)" do
    connection = Kitchen::Transport::Ssh.new({}).connection(hostname: "h", password: "hunter2")
    expect(connection.inspect).to include("hunter2")
    expect(Kitchen::Util.mask_values(connection.inspect, %w{password})).not_to include("hunter2")
  end
end
