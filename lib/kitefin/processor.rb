# frozen_string_literal: true

require 'logger'
require 'kitefin/db'
require 'kitefin/quarantine'
require 'kitefin/sources/crm'
require 'kitefin/sources/csv'
require 'kitefin/sources/erp'

module Kitefin
  # Applies one raw delivery to the shipment state.
  module Processor
    SOURCES = %w[erp crm csv].freeze

    # Raised when there is no raw delivery with that id.
    class InvalidDelivery < StandardError; end

    # Returns :applied, :duplicate, :stale, :pending or :quarantined.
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
      event, reason = parse(delivery)
      return quarantine(db, logger, raw_id: raw_id, source: source, reason: reason) if reason

      Quarantine.resolve(db, raw_id)
      apply(db, raw_id, source, event)
    end

    def self.parse(delivery)
      case delivery[:source]
      when 'erp' then Sources::ERP.parse(delivery[:payload])
      when 'crm' then Sources::CRM.parse(delivery[:payload])
      when 'csv' then Sources::CSV.parse(delivery[:payload], delivery[:batch_seq])
      else [nil, 'unsupported source']
      end
    end

    def self.quarantine(db, logger, **entry)
      Quarantine.add(db, **entry)
      logger.error("quarantined raw_id=#{entry[:raw_id]} source=#{entry[:source].inspect} " \
                   "reason=#{entry[:reason].inspect}")
      :quarantined
    end

    def self.apply(db, raw_id, source, event)
      lock(db, event.shipment_key)
      return apply_row(db, raw_id, event) if source == 'csv'
      return :duplicate unless first_delivery?(db, source, event)

      source == 'erp' ? apply_shipment(db, event) : apply_customer(db, raw_id, event)
    end

    # A CSV row has no event_id: its content hash identifies it.
    def self.apply_row(db, raw_id, event)
      row = event.attributes.merge(content_hash: event.event_id, raw_id: raw_id,
                                   shipment_key: event.shipment_key, batch_seq: event.version)
      return :duplicate if db[:csv_rows].insert_conflict.returning(:raw_id).insert(row).empty?

      db[:shipments].first(shipment_key: event.shipment_key) ? :applied : hold(db, raw_id, 'csv', event)
    end

    def self.hold(db, raw_id, source, event)
      db[:pending_records].insert(raw_id: raw_id, source: source, shipment_key: event.shipment_key)
      :pending
    end

    def self.apply_shipment(db, event)
      outcome = upsert(db[:shipments], :erp_version, event)
      apply_pending(db, event.shipment_key) if outcome == :applied
      outcome
    end

    def self.apply_customer(db, raw_id, event)
      return upsert(db[:customers], :crm_version, event) if db[:shipments].first(shipment_key: event.shipment_key)

      hold(db, raw_id, 'crm', event)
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
    # CSV rows are already stored, so they only stop being pending.
    def self.apply_pending(db, shipment_key)
      waiting = db[:pending_records].where(shipment_key: shipment_key, resolved_at: nil)
      waiting.where(source: 'crm').select_order_map(:raw_id).each do |raw_id|
        event, = Sources::CRM.parse(read(db, raw_id)[:payload])
        upsert(db[:customers], :crm_version, event)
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
    private_class_method :read, :handle, :parse, :quarantine, :apply, :apply_row, :hold, :apply_shipment,
                         :apply_customer, :upsert, :apply_pending, :lock, :first_delivery?
  end
end
