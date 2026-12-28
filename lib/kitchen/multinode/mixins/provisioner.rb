# frozen_string_literal: true

require_relative "plugin"

module Kitchen
  module Multinode
    module Mixins
      # Native Provisioner contract: declares requirements in capabilities.yml (requires).
      module Provisioner
        include Plugin

        def self.included(base)
          base.extend(Plugin::ClassMethods)
        end

        def multinode_plugin_type
          "provisioner"
        end

        # Requirements of this plugin. Override to derive them from configuration.
        def multinode_requirements
          multinode_capabilities.requirements(source: "provisioner #{API.plugin_label(self)}")
        end
      end
    end
  end
end
