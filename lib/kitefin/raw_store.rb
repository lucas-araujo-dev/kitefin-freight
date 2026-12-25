# frozen_string_literal: true

require 'kitefin/db'

module Kitefin
  # Every delivery exactly as received, stored before any processing (RF-1).
  module RawStore
    # Returns the raw delivery id. A repeated payload gets a new row.
    def self.append(source:, payload:, batch_seq: nil, db: DB.default)
      # The database would coerce these silently (3.7 would be stored as 4).
      raise ArgumentError, 'source must be a String' unless source.is_a?(String)
      raise ArgumentError, 'batch_seq must be an Integer' unless batch_seq.nil? || batch_seq.is_a?(Integer)

      db[:raw_deliveries].insert(source: source, payload: Sequel.blob(payload), batch_seq: batch_seq)
    end
  end
end
