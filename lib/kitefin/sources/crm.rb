# frozen_string_literal: true

require 'kitefin/sources/erp'

module Kitefin
  module Sources
    # CRM event: a JSON object with event_id, version, shipment_key, customer_id,
    # name, contact and address. ERP-owned fields are accepted and ignored (RF-5); any
    # other field quarantines the record, which is how a renamed one shows up.
    module CRM
      OPTIONAL_TEXT = ->(value) { value.nil? || ERP::TEXT.call(value) }
      IGNORED = (ERP::FIELDS.keys - %w[event_id version shipment_key]).to_h { |name| [name, ->(_) { true }] }
      FIELDS = ERP::FIELDS.slice('event_id', 'version', 'shipment_key').merge(IGNORED).merge(
        'customer_id' => ERP::TEXT, 'name' => ERP::TEXT, 'contact' => OPTIONAL_TEXT, 'address' => OPTIONAL_TEXT
      ).freeze

      # Returns [event, nil], or [nil, reason] when the payload does not follow the format.
      def self.parse(payload)
        data, reason = Schema.read(payload, FIELDS)
        return [nil, reason] if reason

        attributes = { crm_customer_id: data['customer_id'], name: data['name'],
                       contact: data['contact'], address: data['address'] }
        key = ShipmentKey.normalize(data['shipment_key'])
        [ERP::Event.new(data['event_id'], data['version'], key, attributes), nil]
      end
    end
  end
end
