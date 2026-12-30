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

  it "runs kitchen exec and kitchen login through Instance#remote_exec and #login with guest_state" do
    # Kitchen::Multinode::InstanceCommands prepends both methods and reads state via guest_state.
    expect(Kitchen::Instance.instance_method(:remote_exec).arity).to eq(1)
    expect(Kitchen::Instance.instance_method(:login).arity).to eq(0)
    expect(Kitchen::Instance.private_instance_methods).to include(:guest_state)
    expect(Kitchen::Instance.instance_method(:guest_state).arity).to eq(1)
    expect(Kitchen::Instance.ancestors.first).to eq(Kitchen::Multinode::InstanceCommands)

    require "kitchen/command/exec"
    source = File.read(Kitchen::Command::Exec.instance_method(:call).source_location.first)
    expect(source).to include("instance.remote_exec(options[:command])")
  end

  it "serializes no_parallel_for actions by the class of instance.verifier" do
    # verifier multinode therefore applies its delegate's declaration itself.
    expect(Kitchen::Verifier::Base).to respond_to(:serial_actions)
    source = File.read(Kitchen::Instance.instance_method(:verify_action).source_location.first)
    expect(source).to include("verify: instance.verifier", "plugin_class.serial_actions")
  end
end
