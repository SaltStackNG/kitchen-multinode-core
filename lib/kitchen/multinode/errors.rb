# frozen_string_literal: true

require "kitchen/errors"

module Kitchen
  module Multinode
    # Errors are part of the standard Kitchen hierarchy so the CLI, logging and
    # action handling work without changes to Kitchen itself.

    # User configuration error (topology, requires, transport). Detected before create.
    class ConfigurationError < Kitchen::UserError; end

    # Invalid topology.
    class TopologyError < ConfigurationError; end

    # A required capability is missing, unavailable or unconfirmed.
    class CapabilityError < ConfigurationError; end

    # A plugin declared an unsupported contract version.
    class IncompatibleAPIError < ConfigurationError; end

    # An endpoint is invalid or incompatible with the selected transport.
    class EndpointError < ConfigurationError; end

    # A plugin violated the contract (plugin implementation bug, not a user error).
    class ContractViolation < Kitchen::ClientError; end

    # Inventory does not match the schema.
    class InventoryError < ContractViolation; end
  end
end
