# frozen_string_literal: true

require "fileutils"
require "open3"
require "securerandom"
require "yaml"

# A throwaway Kitchen project under <repo>/tmp/integration that runs the real
# `kitchen` CLI in a subprocess with the prototype plugins on the load path.
class KitchenProject
  REPO_ROOT = File.expand_path("../..", __dir__)
  PLUGINS = File.join(REPO_ROOT, "spec/fixtures/prototype/plugins")
  Result = Struct.new(:output, :status) do
    def success? = status.success?
  end

  attr_reader :root

  def initialize(config)
    @root = File.join(REPO_ROOT, "tmp", "integration", SecureRandom.hex(6))
    FileUtils.mkdir_p(@root)
    File.write(File.join(@root, "kitchen.yml"), YAML.dump(deep_stringify(config)))
  end

  def kitchen(*args, env: {})
    env = { "KITCHEN_NODE" => nil }.merge(env).merge(
      "RUBYLIB" => [PLUGINS, File.join(REPO_ROOT, "lib"), ENV["RUBYLIB"]].compact.join(File::PATH_SEPARATOR),
      # Never read the developer's ~/.kitchen/config.yml.
      "KITCHEN_GLOBAL_YAML" => File.join(@root, "no-global-config.yml"),
    )
    output, status = Open3.capture2e(env, RbConfig.ruby, Gem.bin_path("test-kitchen", "kitchen"), *args, chdir: @root)
    Result.new(output, status)
  end

  def state(instance)
    path = File.join(@root, ".kitchen", "#{instance}.yml")
    File.exist?(path) ? YAML.safe_load_file(path) : nil
  end

  def stand_dir(instance, node = nil)
    File.join(*[@root, ".kitchen", "mn_fake", instance, node].compact)
  end

  def instance_log(instance)
    path = File.join(@root, ".kitchen", "logs", "#{instance}.log")
    File.exist?(path) ? File.read(path) : ""
  end

  def connection_log
    path = File.join(@root, ".kitchen", "mn_local.log")
    File.exist?(path) ? File.readlines(path, chomp: true).map(&:split) : []
  end

  def cleanup
    FileUtils.rm_rf(@root)
  end

  private

  def deep_stringify(obj)
    case obj
    when Hash then obj.to_h { |k, v| [k.to_s, deep_stringify(v)] }
    when Array then obj.map { |v| deep_stringify(v) }
    else obj
    end
  end
end
