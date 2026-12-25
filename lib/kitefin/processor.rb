# frozen_string_literal: true

require 'logger'
require 'kitefin/db'
require 'kitefin/quarantine'
require 'kitefin/sources/erp'

module Kitefin
  # Applies one raw delivery to the shipment state.
  module Processor
    # Raised when there is no raw delivery with that id.
    class InvalidDelivery < StandardError; end

    # Returns :applied, :duplicate, :stale or :quarantined.
    def self.process(raw_id, db: DB.default, logger: Logger.new($stderr))
      logger.info("process start raw_id=#{raw_id}")
      outcome = db.transaction { handle(db, read(db, raw_id), logger) }
      logger.info("process done raw_id=#{raw_id} outcome=#{outcome}")
      outcome
    rescue StandardError => e
      logger.error("process failed raw_id=#{raw_id} error=#{e.class}")
      raise
    end

    def self.read(db, raw_id)
      # PostgreSQL would coerce '1' into an id.
      delivery = db[:raw_deliveries].first(id: raw_id) if raw_id.is_a?(Integer)
      delivery or raise InvalidDelivery, "raw delivery #{raw_id} not found"
    end

    def self.handle(db, delivery, logger)
      raw_id, source = delivery.values_at(:id, :source)
      event, reason = source == 'erp' ? Sources::ERP.parse(delivery[:payload]) : [nil, 'unsupported source']
      return quarantine(db, logger, raw_id: raw_id, source: source, reason: reason) if reason

      Quarantine.resolve(db, raw_id)
      apply(db, event)
    end

    def self.quarantine(db, logger, **entry)
      Quarantine.add(db, **entry)
      logger.error("quarantined raw_id=#{entry[:raw_id]} source=#{entry[:source].inspect} " \
                   "reason=#{entry[:reason].inspect}")
      :quarantined
    end

    def self.apply(db, event)
      lock(db, event.shipment_key)
      return :duplicate unless first_delivery?(db, event)

      current = db[:shipments].first(shipment_key: event.shipment_key)
      return :stale if current && current[:erp_version] >= event.version

      row = event.attributes.merge(erp_version: event.version)
      db[:shipments].insert_conflict(target: :shipment_key, update: row)
                    .insert(row.merge(shipment_key: event.shipment_key))
      :applied
    end

    # Held until the transaction ends. Works for a shipment that does not exist yet.
    def self.lock(db, shipment_key)
      db.get(Sequel.function(:pg_advisory_xact_lock, Sequel.function(:hashtextextended, shipment_key, 0)))
    end

    # The insert waits for a concurrent delivery of the same event_id, whatever its key.
    def self.first_delivery?(db, event)
      !db[:processed_events].insert_conflict.returning(:event_id)
                            .insert(source: 'erp', event_id: event.event_id).empty?
    end
    private_class_method :read, :handle, :quarantine, :apply, :lock, :first_delivery?
  end
end
