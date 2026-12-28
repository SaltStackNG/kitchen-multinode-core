# frozen_string_literal: true

require "kitchen"

require_relative "multinode/version"
require_relative "multinode/errors"
require_relative "multinode/api"
require_relative "multinode/schema"
require_relative "multinode/topology"
require_relative "multinode/requirements"
require_relative "multinode/capabilities"
require_relative "multinode/inventory"
require_relative "multinode/secret_ref"
require_relative "multinode/endpoint_adapters"
require_relative "multinode/legacy"
require_relative "multinode/connections"
require_relative "multinode/lifecycle_api"
require_relative "multinode/context"
require_relative "multinode/mixins/driver"
require_relative "multinode/mixins/transport"
require_relative "multinode/mixins/provisioner"
require_relative "multinode/mixins/verifier"

module Kitchen
  # Optional multi-node extension for Test Kitchen.
  # One Kitchen instance is one isolated stand of one or more nodes.
  module Multinode
    MINIMUM_KITCHEN_VERSION = "4.3.0"
  end
end
