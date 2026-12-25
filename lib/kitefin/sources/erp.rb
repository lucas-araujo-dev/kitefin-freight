# frozen_string_literal: true

require 'date'
require 'json'
require 'kitefin/shipment_key'

module Kitefin
  module Sources
    # ERP event: a JSON object with event_id, version, shipment_key and a full
    # snapshot of the ERP-owned fields: status, shipped_on, delivered_on, amount.
    # deleted (true or false, optional) or status 'cancelled' marks a soft delete.
    module ERP
      Event = Struct.new(:event_id, :version, :shipment_key, :attributes)

      # What each field must look like. Dates and amounts are checked here because
      # PostgreSQL also accepts 'today' or 'NaN', which would break replay.
      # 255 characters keeps every key within what PostgreSQL can index.
      TEXT = lambda do |value|
        value.is_a?(String) && value.length <= 255 && !value.strip.empty? && !value.include?("\0")
      end
      DATE = lambda do |value|
        value.nil? || (value.to_s.match?(/\A(?!0000)\d{4}-\d\d-\d\d\z/) &&
          Date.valid_date?(*value.split('-').map(&:to_i)))
      end
      FIELDS = {
        'event_id' => TEXT,
        'version' => ->(value) { value.is_a?(Integer) && value.between?(0, (2**63) - 1) },
        'shipment_key' => ->(value) { TEXT.call(value) && !ShipmentKey.normalize(value).empty? },
        'status' => TEXT,
        'deleted' => ->(value) { [nil, true, false].include?(value) },
        'shipped_on' => DATE,
        'delivered_on' => DATE,
        'amount' => ->(value) { value.nil? || (value.is_a?(String) && value.match?(/\A-?\d{1,15}(\.\d{1,6})?\z/)) }
      }.freeze

      # Returns the Event, or nil when the payload does not follow the format.
      def self.parse(payload)
        data = decode(payload)
        return unless data.is_a?(Hash) && FIELDS.all? { |name, valid| valid.call(data[name]) }

        Event.new(data['event_id'], data['version'], ShipmentKey.normalize(data['shipment_key']), attributes(data))
      end

      def self.attributes(data)
        fields = data.slice('status', 'shipped_on', 'delivered_on', 'amount').transform_keys(&:to_sym)
        fields.merge(deleted: data['deleted'] == true || data['status'] == 'cancelled')
      end

      def self.decode(payload)
        text = String.new(payload, encoding: Encoding::UTF_8)
        JSON.parse(text) if text.valid_encoding?
      rescue JSON::ParserError
        nil # The parser message quotes the payload, which may hold personal data.
      end
      private_class_method :attributes, :decode
    end
  end
end
