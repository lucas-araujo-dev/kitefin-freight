# frozen_string_literal: true

require 'kitefin/db'

module Kitefin
  # Every delivery exactly as received, stored before any processing (RF-1).
  module RawStore
    # Returns the raw delivery id. A repeated payload gets a new row.
    def self.append(source:, payload:, batch_seq: nil, db: DB.default)
      db[:raw_deliveries].insert(source: source, payload: Sequel.blob(payload), batch_seq: batch_seq)
    end
  end
end
