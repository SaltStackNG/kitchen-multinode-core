# frozen_string_literal: true

require "json"
require "open3"
require "rbconfig"

RSpec.describe "RSpec shared examples" do
  before(:all) do
    usage = File.join(__dir__, "fixtures/usage/contract_usage.rb")
    env = { "RUBYLIB" => [GOOD_PLUGINS, BROKEN_PLUGINS, ENV["RUBYLIB"]].compact.join(File::PATH_SEPARATOR) }
    output, = Open3.capture2e(env, RbConfig.ruby, Gem.bin_path("rspec-core", "rspec"),
      "--no-color", "--options", File::NULL, "--format", "json", usage)
    json = output[output.index("{")..]
    @examples = JSON.parse(json).fetch("examples").to_h do |e|
      [e["full_description"], [e["status"], e.dig("exception", "message").to_s]]
    end
  end

  def outcome(group, rule)
    @examples.fetch("#{group} behaves like a kitchen-multinode plugin satisfies contract rule #{rule}")
  end

  it "passes for conforming plugins, including the live driver lifecycle" do
    passing = @examples.select { |name, _| name.start_with?("Kitchen::Driver::MnFake", "Kitchen::Transport::MnLocal", "Kitchen::Provisioner::MnFake", "fake verifier") }
    expect(passing.size).to eq(7 + 4 + 5 + 4 + 4)
    expect(passing.reject { |_, (status, _)| status == "passed" }.keys).to eq([])
  end

  it "fails exactly the broken rules, with the violation in the failure message" do
    %w[api_version topology_validation probe lifecycle_methods access].each do |rule|
      status, message = outcome("Kitchen::Driver::BrokenDriver", rule)
      expect(status).to eq("failed"), rule
      expect(message).to include("contract violations:").and include("#{rule}:")
    end
    %w[mixin capabilities].each { |rule| expect(outcome("Kitchen::Driver::BrokenDriver", rule).first).to eq("passed") }

    %w[endpoint_validation connection_for].each do |rule|
      expect(outcome("Kitchen::Transport::BrokenTransport", rule).first).to eq("failed"), rule
    end
    expect(outcome("Kitchen::Transport::BrokenTransport", "api_version").first).to eq("passed")
  end
end
