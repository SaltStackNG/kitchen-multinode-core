# frozen_string_literal: true

require_relative "errors"

module Kitchen
  module Multinode
    # Resolves *_ref secret references from inventory endpoints.
    #
    #   env:NAME        value of an environment variable
    #   file:/path      a file (its path, or its content with trailing newline removed)
    #   /absolute/path  same as file:/absolute/path
    #
    # Resolved values are handed to the transport in memory only; they are never written
    # to Kitchen state or logged. Messages name the reference, which is not a secret.
    module SecretRef
      module_function

      # A path to a file holding the secret (for example an SSH private key).
      def path(ref)
        scheme, target = parse(ref)
        unless scheme == "file"
          raise ConfigurationError, "secret reference #{ref.inspect} must point to a file (file:/path or /path)"
        end
        raise ConfigurationError, "secret file for reference #{ref.inspect} does not exist" unless File.file?(target)

        target
      end

      # The secret value itself (for example a password).
      def value(ref)
        scheme, target = parse(ref)
        case scheme
        when "env"
          ENV.fetch(target) { raise ConfigurationError, "environment variable for secret reference #{ref.inspect} is not set" }
        when "file"
          File.read(path(ref)).chomp
        end
      end

      def parse(ref)
        case ref
        when %r{\Aenv:([A-Za-z_][A-Za-z0-9_]*)\z} then ["env", Regexp.last_match(1)]
        when %r{\Afile:(/.+)\z} then ["file", Regexp.last_match(1)]
        when %r{\A/} then ["file", ref]
        else
          raise ConfigurationError, "unsupported secret reference #{ref.inspect}; use env:NAME, file:/path or /path"
        end
      end
      private_class_method :parse
    end
  end
end
