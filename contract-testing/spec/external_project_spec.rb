# frozen_string_literal: true

require "bundler"
require "fileutils"
require "open3"
require "securerandom"

# Acceptance: the SDK works from an independent project with its own Gemfile.
RSpec.describe "Independent plugin project" do
  let(:template) { File.join(__dir__, "fixtures/external_project") }
  let(:project) { File.join(REPO_ROOT, "tmp", "external-#{SecureRandom.hex(6)}") }

  after { FileUtils.rm_rf(project) unless ENV["KEEP_EXTERNAL_PROJECT"] }

  def run(env, *command)
    Bundler.with_unbundled_env { Open3.capture2e(env, *command, chdir: project) }
  end

  it "installs both gems from its own Gemfile and runs the shared examples" do
    FileUtils.mkdir_p(project)
    FileUtils.cp_r(File.join(template, "spec"), project)
    gemfile = File.read(File.join(template, "Gemfile.template"))
      .sub("@CORE@", REPO_ROOT).sub("@SDK@", File.join(REPO_ROOT, "contract-testing"))
    File.write(File.join(project, "Gemfile"), gemfile)

    env = {
      "BUNDLE_GEMFILE" => File.join(project, "Gemfile"),
      # Reuse gems already installed for this repository; --local never touches the network.
      "BUNDLE_PATH" => File.join(REPO_ROOT, "vendor/bundle"),
      "BUNDLE_USER_HOME" => File.join(REPO_ROOT, ".bundle/user"),
      "BUNDLE_APP_CONFIG" => File.join(project, ".bundle"),
      "TMPDIR" => ENV.fetch("TMPDIR"),
      "MN_PLUGIN_PATH" => GOOD_PLUGINS,
    }
    output, status = run(env, "bundle", "install", "--local", "--quiet")
    expect(status.success?).to be(true), output

    output, status = run(env, "bundle", "exec", "rspec", "--no-color", "spec")
    expect(status.success?).to be(true), output
    expect(output).to match(/12 examples, 0 failures/)
    expect(File.read(File.join(project, "Gemfile.lock"))).to include("remote: #{File.join(REPO_ROOT, "contract-testing")}")
  end
end
