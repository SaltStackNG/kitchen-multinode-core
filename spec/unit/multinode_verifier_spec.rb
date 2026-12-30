# frozen_string_literal: true

require "tempfile"
require "kitchen/verifier/multinode"
require_relative "../support/kitchen_instance"

RSpec.describe Kitchen::Verifier::Multinode do
  include KitchenInstanceHelper

  let(:key) { Tempfile.new("node-key").tap(&:close) }
  let(:instance) do
    kitchen_instance(
      driver: { name: "mn_fake", topology: { nodes: { "node-a" => {}, "node-b" => {} } } },
      transport: { name: "ssh" },
      provisioner: { name: "mn_fake" },
      verifier: { name: "multinode", delegate: { name: "shell", command: "true" } },
      platforms: [{ name: "fake" }],
      suites: [{ name: "pair" }]
    )
  end

  after { key.unlink }

  around do |example|
    ENV["MN_VERIFIER_PASSWORD"] = "hunter2"
    example.run
  ensure
    ENV.delete("MN_VERIFIER_PASSWORD")
  end

  def state_with(access)
    nodes = %w[node-a node-b].to_h { |n| [n, { "kind" => "fake", "platform" => "fake", "access" => access }] }
    Kitchen::Multinode::Inventory.build(instance: instance.name, nodes:).store({ last_action: "create" })
  end

  def node_state(state, node = "node-a")
    instance.verifier.send(:node_state, Kitchen::Multinode::Context.new(instance, state), node)
  end

  it "maps an ssh endpoint to the state keys kitchen-inspec and Kitchen's ssh transport read" do
    state = state_with("ssh" => { "endpoint_schema" => 1, "host" => "10.0.0.5", "port" => 2222, "user" => "kitchen",
                                  "key_ref" => "file:#{key.path}" })

    expect(node_state(state)).to include(hostname: "10.0.0.5", port: 2222, username: "kitchen", ssh_key: key.path,
      multinode_node: "node-a")
    # kitchen-inspec builds its options from transport.diagnose.merge(state) and connection_options.
    options = instance.transport.send(:connection_options, instance.transport.diagnose.merge(node_state(state)))
    expect(options).to include(hostname: "10.0.0.5", port: 2222, username: "kitchen", keys: [key.path])
  end

  it "never hands a password to the delegate and uses the key instead" do
    state = state_with("ssh" => { "endpoint_schema" => 1, "host" => "10.0.0.5", "key_ref" => "file:#{key.path}",
                                  "password_ref" => "env:MN_VERIFIER_PASSWORD" })

    expect(node_state(state)).not_to have_key(:password)
    expect(node_state(state).inspect).not_to include("hunter2")
  end

  it "rejects a node that offers only a password" do
    state = state_with("ssh" => { "endpoint_schema" => 1, "host" => "10.0.0.5", "password_ref" => "env:MN_VERIFIER_PASSWORD" })

    expect { node_state(state) }.to raise_error(Kitchen::Multinode::EndpointError, /offers only password_ref.*publish a key_ref/)
  end

  it "leaves the Kitchen state untouched" do
    state = state_with("ssh" => { "endpoint_schema" => 1, "host" => "10.0.0.5", "key_ref" => "file:#{key.path}" })
    before = Marshal.load(Marshal.dump(state))

    node_state(state)

    expect(state).to eq(before)
  end

  it "builds one delegate per node with the Kitchen settings of the adapter" do
    delegate = instance.verifier.send(:delegate_for, "node-b")

    expect(delegate).to be_a(Kitchen::Verifier::Shell)
    expect(delegate[:kitchen_root]).to eq(instance.verifier[:kitchen_root])
    expect(delegate[:suite_name]).to eq("pair")
    expect(instance.verifier.send(:delegate_for, "node-a")).not_to equal(delegate)
  end
end
