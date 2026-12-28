# frozen_string_literal: true

require "fileutils"
require "securerandom"
require "yaml"
require "kitchen"
require_relative "kitchen_project"

$LOAD_PATH.unshift(KitchenProject::PLUGINS) unless $LOAD_PATH.include?(KitchenProject::PLUGINS)

# Builds real Kitchen::Instance objects in-process from a kitchen.yml written to
# <repo>/tmp/unit, with the prototype plugins on the load path.
module KitchenInstanceHelper
  def kitchen_instance(config, name = nil)
    root = File.join(KitchenProject::REPO_ROOT, "tmp", "unit", SecureRandom.hex(6))
    FileUtils.mkdir_p(root)
    (@kitchen_roots ||= []) << root
    path = File.join(root, "kitchen.yml")
    File.write(path, YAML.dump(JSON.parse(JSON.generate(config))))
    loader = Kitchen::Loader::YAML.new(project_config: path, global_config: File.join(root, "none.yml"))
    instances = Kitchen::Config.new(loader:, kitchen_root: root, log_level: :warn).instances
    name ? instances.get(name) : instances.first
  end

  def cleanup_kitchen_roots
    Array(@kitchen_roots).each { |root| FileUtils.rm_rf(root) }
  end

  def self.included(base)
    base.after { cleanup_kitchen_roots }
  end
end
