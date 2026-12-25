# frozen_string_literal: true

require 'logger'
require 'kitefin/db'
require 'kitefin/sources/crm'
require 'kitefin/sources/erp'

module Kitefin
  # Applies one raw delivery to the shipment state.
  module Processor
    SOURCES = { 'erp' => Sources::ERP, 'crm' => Sources::CRM }.freeze

    # The message never carries payload content.
    class InvalidDelivery < StandardError; end

    # Returns :applied, :duplicate, :stale or :pending.
    def self.process(raw_id, db: DB.default, logger: Logger.new($stderr))
      logger.info("process start raw_id=#{raw_id}")
      outcome = db.transaction { apply(db, raw_id, *read(db, raw_id)) }
      logger.info("process done raw_id=#{raw_id} outcome=#{outcome}")
      outcome
    rescue StandardError => e
      logger.error("process failed raw_id=#{raw_id} error=#{e.class}")
      raise
    end

    # Returns [source, event].
    def self.read(db, raw_id)
      # PostgreSQL would coerce '1' into an id.
      delivery = db[:raw_deliveries].first(id: raw_id) if raw_id.is_a?(Integer)
      source = delivery && delivery[:source]
      event = SOURCES[source]&.parse(delivery[:payload])
      event or raise InvalidDelivery, "raw delivery #{raw_id} is not a valid event"
      [source, event]
    end

    def self.apply(db, raw_id, source, event)
      lock(db, event.shipment_key)
      return :duplicate unless first_delivery?(db, source, event)

      source == 'erp' ? apply_shipment(db, event) : apply_customer(db, raw_id, event)
    end

    def self.apply_shipment(db, event)
      outcome = upsert(db[:shipments], :erp_version, event)
      apply_pending(db, event.shipment_key) if outcome == :applied
      outcome
    end

    def self.apply_customer(db, raw_id, event)
      return upsert(db[:customers], :crm_version, event) if db[:shipments].first(shipment_key: event.shipment_key)

      db[:pending_records].insert(raw_id: raw_id, source: 'crm', shipment_key: event.shipment_key)
      :pending
    end

    # Writes only when the version is newer than the one the same source applied.
    def self.upsert(table, version_column, event)
      current = table.first(shipment_key: event.shipment_key)
      return :stale if current && current[version_column] >= event.version

      row = event.attributes.merge(version_column => event.version)
      table.insert_conflict(target: :shipment_key, update: row).insert(row.merge(shipment_key: event.shipment_key))
      :applied
    end

    # Runs under the shipment lock of the delivery that created the shipment.
    def self.apply_pending(db, shipment_key)
      waiting = db[:pending_records].where(shipment_key: shipment_key, source: 'crm', resolved_at: nil)
      waiting.select_order_map(:raw_id).each do |raw_id|
        upsert(db[:customers], :crm_version, read(db, raw_id).last)
      end
      waiting.update(resolved_at: Sequel::CURRENT_TIMESTAMP)
    end

    # Held until the transaction ends. Works for a shipment that does not exist yet.
    def self.lock(db, shipment_key)
      db.get(Sequel.function(:pg_advisory_xact_lock, Sequel.function(:hashtextextended, shipment_key, 0)))
    end

    # The insert waits for a concurrent delivery of the same event_id, whatever its key.
    def self.first_delivery?(db, source, event)
      !db[:processed_events].insert_conflict.returning(:event_id)
                            .insert(source: source, event_id: event.event_id).empty?
    end
    private_class_method :read, :apply, :apply_shipment, :apply_customer, :upsert, :apply_pending,
                         :lock, :first_delivery?
  end
end
