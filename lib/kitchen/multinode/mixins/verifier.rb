# frozen_string_literal: true

require_relative "plugin"

module Kitchen
  module Multinode
    module Mixins
      # Native Verifier contract: declares requirements in capabilities.yml (requires).
      module Verifier
        include Plugin

        def self.included(base)
          base.extend(Plugin::ClassMethods)
        end

        def multinode_plugin_type
          "verifier"
        end

        # Requirements of this plugin. Override to derive them from configuration.
        def multinode_requirements
          multinode_capabilities.requirements(source: "verifier #{API.plugin_label(self)}")
        end
      end
    end
  end
end
