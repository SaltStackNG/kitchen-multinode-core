# frozen_string_literal: true

require_relative "../secret_ref"

module Kitchen
  module Multinode
    module EndpointAdapters
      # ssh v1 -> state keys of Kitchen::Transport::Ssh. Kitchen masks :password in its logs.
      module Ssh
        module_function

        def to_state(endpoint)
          state = { hostname: endpoint.fetch("host") }
          state[:port] = endpoint["port"] if endpoint["port"]
          state[:username] = endpoint["user"] if endpoint["user"]
          state[:ssh_key] = SecretRef.path(endpoint["key_ref"]) if endpoint["key_ref"]
          state[:password] = SecretRef.value(endpoint["password_ref"]) if endpoint["password_ref"]
          state
        end
      end
    end
  end
end
