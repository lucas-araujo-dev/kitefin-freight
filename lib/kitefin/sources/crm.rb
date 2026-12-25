# frozen_string_literal: true

require 'kitefin/sources/erp'

module Kitefin
  module Sources
    # CRM event: a JSON object with event_id, version, shipment_key, customer_id,
    # name, contact and address. Anything else, such as a status, is ignored.
    module CRM
      OPTIONAL_TEXT = ->(value) { value.nil? || ERP::TEXT.call(value) }
      FIELDS = ERP::FIELDS.slice('event_id', 'version', 'shipment_key').merge(
        'customer_id' => ERP::TEXT, 'name' => ERP::TEXT, 'contact' => OPTIONAL_TEXT, 'address' => OPTIONAL_TEXT
      ).freeze

      # Returns the Event, or nil when the payload does not follow the format.
      def self.parse(payload)
        data = ERP.decode(payload)
        return unless data.is_a?(Hash) && FIELDS.all? { |name, valid| valid.call(data[name]) }

        ERP::Event.new(data['event_id'], data['version'], ShipmentKey.normalize(data['shipment_key']),
                       { crm_customer_id: data['customer_id'], name: data['name'],
                         contact: data['contact'], address: data['address'] })
      end
    end
  end
end
