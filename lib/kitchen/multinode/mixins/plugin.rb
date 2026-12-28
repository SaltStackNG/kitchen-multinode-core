# frozen_string_literal: true

require_relative "../api"
require_relative "../capabilities"

module Kitchen
  module Multinode
    module Mixins
      # Shared part of the Native plugin contract. Included through the typed mixins.
      #
      #   class MyDriver < Kitchen::Driver::Base
      #     include Kitchen::Multinode::Mixins::Driver
      #     multinode_api_version 1
      #     multinode_capabilities_path File.expand_path("capabilities.yml", __dir__)
      #   end
      module Plugin
        def self.included(base)
          base.extend(ClassMethods)
        end

        module ClassMethods
          # Declares (with an argument) or returns the implemented contract version.
          def multinode_api_version(version = nil)
            return @multinode_api_version = version unless version.nil?

            inherited_setting(:@multinode_api_version)
          end

          # Declares (with an argument) or returns the path of the shipped capabilities.yml.
          def multinode_capabilities_path(path = nil)
            return @multinode_capabilities_path = path unless path.nil?

            inherited_setting(:@multinode_capabilities_path)
          end

          private

          def inherited_setting(ivar)
            ancestors.each do |klass|
              return klass.instance_variable_get(ivar) if klass.instance_variable_defined?(ivar)
            end
            nil
          end
        end

        def multinode_api_version
          self.class.multinode_api_version
        end

        def multinode_capabilities
          @multinode_capabilities ||= Capabilities.load(
            self.class.multinode_capabilities_path,
            plugin_type: multinode_plugin_type,
            plugin: API.plugin_label(self)
          )
        end

        def multinode_plugin_type
          raise NotImplementedError, "#{self.class} must include a typed Kitchen::Multinode::Mixins module"
        end
      end
    end
  end
end
