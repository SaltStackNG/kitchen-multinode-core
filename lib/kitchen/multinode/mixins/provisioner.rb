# frozen_string_literal: true

require_relative "plugin"
require_relative "../context"
require_relative "../legacy"

module Kitchen
  module Multinode
    module Mixins
      # Native Provisioner contract: declares requirements in capabilities.yml (requires)
      # and reaches nodes through Context.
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

        # Combinations with a Legacy driver are static, so they are rejected while Kitchen
        # loads the configuration, before any resource exists. Native drivers check the
        # combination in #create (Mixins::Driver#multinode_preflight!).
        def finalize_config!(instance)
          super
          API.check!(self)
          Legacy.check!(instance, self)
          self
        end

        def multinode_context(state)
          Context.new(instance, state)
        end

        # Yields Connections by node name and closes all of them afterwards, also on error.
        def with_multinode_connections(state, &block)
          multinode_context(state).with_connections(&block)
        end
      end
    end
  end
end
