# frozen_string_literal: true

require "fileutils"
require "json"
require "tmpdir"
require "yaml"
require "kitchen"

module Kitchen
  module Multinode
    module ContractTesting
      # A throwaway Kitchen project that builds real Kitchen::Instance objects in-process
      # from a kitchen.yml hash. The developer's global Kitchen config is never read.
      #
      #   project = KitchenProject.new(driver: {...}, platforms: [...], suites: [...])
      #   instance = project.instance
      #   ...
      #   project.cleanup
      class KitchenProject
        attr_reader :root

        def initialize(config, root: nil)
          @root = root || Dir.mktmpdir("kitchen-multinode-contract")
          FileUtils.mkdir_p(@root)
          File.write(File.join(@root, "kitchen.yml"), YAML.dump(JSON.parse(JSON.generate(config))))
        end

        def instances
          loader = Kitchen::Loader::YAML.new(
            project_config: File.join(@root, "kitchen.yml"),
            global_config: File.join(@root, "no-global-config.yml")
          )
          Kitchen::Config.new(loader:, kitchen_root: @root, log_level: :warn).instances
        end

        # The named instance, or the first one.
        def instance(name = nil)
          name ? instances.get(name) : instances.first
        end

        def cleanup
          FileUtils.rm_rf(@root)
        end
      end
    end
  end
end
