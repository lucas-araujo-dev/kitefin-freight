# frozen_string_literal: true

require 'json'

module Kitefin
  # Checks a JSON payload against a source's fields. A reason never quotes the
  # payload, which may hold personal data.
  module Schema
    # fields maps each name to a predicate. Returns [data, nil] or [nil, reason].
    def self.read(payload, fields)
      data = decode(payload)
      data.is_a?(Hash) ? check(data, fields) : [nil, 'not a JSON object']
    end

    def self.check(data, fields)
      reason = violations(data, fields)
      reason.empty? ? [data, nil] : [nil, reason.join('; ')]
    end

    # An unknown field is how a renamed one shows up.
    def self.violations(data, fields)
      invalid = fields.reject { |name, valid| valid.call(data[name]) }.keys
      unknown = (data.keys - fields.keys).size
      [("missing or invalid: #{invalid.join(', ')}" if invalid.any?),
       ("unknown fields: #{unknown}" if unknown.positive?)].compact
    end

    def self.decode(payload)
      text = String.new(payload, encoding: Encoding::UTF_8)
      JSON.parse(text) if text.valid_encoding?
    rescue JSON::ParserError
      nil # The parser message quotes the payload.
    end
    private_class_method :violations, :decode
  end
end
