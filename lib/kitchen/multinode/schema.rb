# frozen_string_literal: true

require "json"
require "json_schemer"
require "kitchen/util"

module Kitchen
  module Multinode
    # Validates data against the versioned JSON Schemas shipped in schemas/.
    module Schema
      DIR = File.expand_path("../../../schemas", __dir__)

      # Schema name => file relative to DIR.
      FILES = {
        "topology.v1" => "topology.v1.json",
        "requirements.v1" => "requirements.v1.json",
        "capabilities.v1" => "capabilities.v1.json",
        "inventory.v1" => "inventory.v1.json",
        "endpoint.ssh.v1" => "endpoints/ssh.v1.json",
        "endpoint.local.v1" => "endpoints/local.v1.json",
      }.freeze

      @schemers = {}
      @documents = {}
      @lock = Mutex.new

      class << self
        # Returns a list of error messages; empty when the data is valid.
        # Messages reference JSON pointers, never data values, so secrets are not echoed.
        def errors(name, data)
          document = plain(data)
          schemer(name).validate(document).map do |error|
            pointer = error["data_pointer"].to_s
            message = error["error"].to_s
            # A property name is configuration structure, not a value: naming it is safe and
            # is the only way to tell the user which key is wrong.
            if property_name_error?(document, pointer, error["data"])
              message = "property name #{error["data"].inspect} in #{message}"
            end
            pointer.empty? || message.include?(pointer) ? message : "#{pointer}: #{message}"
          end
        end

        def validate!(name, data, error_class:, subject:)
          problems = errors(name, data)
          return if problems.empty?

          raise error_class, "#{subject} is invalid:\n  - #{problems.uniq.join("\n  - ")}"
        end

        def known?(name)
          FILES.key?(name)
        end

        # Converts Kitchen config/state (symbol keys) into JSON-like data (string keys).
        def plain(data)
          data.is_a?(Hash) ? Kitchen::Util.stringified_hash(data) : data
        end

        private

        def property_name_error?(document, pointer, value)
          return false unless value.is_a?(String)

          target = pointer.split("/").drop(1).reduce(document) do |node, token|
            token = token.gsub("~1", "/").gsub("~0", "~")
            node.is_a?(Array) ? node[Integer(token, exception: false) || -1] : node.is_a?(Hash) && node[token]
          end
          target.is_a?(Hash) && target.key?(value)
        end

        def schemer(name)
          @lock.synchronize do
            @schemers[name] ||= JSONSchemer.schema(document(name), ref_resolver: method(:resolve))
          end
        end

        def document(name)
          @documents[name] ||= begin
            file = FILES.fetch(name) { raise ArgumentError, "unknown schema #{name}" }
            JSON.parse(File.read(File.join(DIR, file))).freeze
          end
        end

        def resolve(uri)
          name = FILES.keys.find { |key| document(key)["$id"] == uri.to_s }
          raise ArgumentError, "unresolvable schema reference #{uri}" unless name

          document(name)
        end
      end
    end
  end
end
