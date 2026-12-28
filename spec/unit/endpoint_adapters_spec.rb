# frozen_string_literal: true

require "tmpdir"
require "kitchen/transport/ssh"

RSpec.describe Kitchen::Multinode::EndpointAdapters do
  around { |ex| Dir.mktmpdir { |dir| @dir = dir; ex.run } }

  let(:key) { File.join(@dir, "id_ed25519").tap { |f| File.write(f, "key") } }

  it "maps an ssh v1 endpoint to Kitchen SSH state keys" do
    state = described_class.state_for("ssh", "endpoint_schema" => 1, "host" => "192.0.2.10", "port" => 2222,
                                              "user" => "kitchen", "key_ref" => key)
    expect(state).to eq(hostname: "192.0.2.10", port: 2222, username: "kitchen", ssh_key: key)
  end

  it "resolves password references, and Kitchen masks the password in connection logs" do
    ENV["MN_SPEC_SSH_PASSWORD"] = "hunter2"
    state = described_class.state_for("ssh", "endpoint_schema" => 1, "host" => "h", "password_ref" => "env:MN_SPEC_SSH_PASSWORD")
    expect(state[:password]).to eq("hunter2")

    connection = Kitchen::Transport::Ssh.new({}).connection(state)
    expect(Kitchen::Util.mask_values(connection.send(:to_s), %w{password ssh_http_proxy_password})).not_to include("hunter2")
  ensure
    ENV.delete("MN_SPEC_SSH_PASSWORD")
  end

  it "maps a local v1 endpoint to no state" do
    expect(described_class.state_for("local", "endpoint_schema" => 1)).to eq({})
  end

  it "rejects endpoint types or versions without an adapter" do
    expect { described_class.state_for("ssh", "endpoint_schema" => 2, "host" => "h") }
      .to raise_error(Kitchen::Multinode::EndpointError, /no endpoint adapter for ssh v2/)
  end
end
