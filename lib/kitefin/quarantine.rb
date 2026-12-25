# frozen_string_literal: true

require 'kitefin/db'

module Kitefin
  # Holds broken deliveries until the cause is fixed. The payload stays in the raw store.
  module Quarantine
    def self.add(db, raw_id:, source:, reason:)
      db[:quarantine].insert_conflict(target: :raw_id, update: { reason: reason, resolved_at: nil })
                     .insert(raw_id: raw_id, source: source, reason: reason)
    end

    def self.resolve(db, raw_id)
      db[:quarantine].where(raw_id: raw_id, resolved_at: nil).update(resolved_at: Sequel::CURRENT_TIMESTAMP)
    end

    # Processes open entries again, in arrival order. Returns a count per outcome.
    def self.replay(db: DB.default, logger: Logger.new($stderr))
      require 'kitefin/processor' # The processor requires this file.
      ids = db[:quarantine].where(resolved_at: nil).select_order_map(:raw_id)
      ids.map { |id| Processor.process(id, db: db, logger: logger) }.tally
    end
  end
end
