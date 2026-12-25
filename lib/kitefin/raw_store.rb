# frozen_string_literal: true

require 'kitefin/db'

module Kitefin
  # Every delivery exactly as received.
  module RawStore
    def self.append(source:, payload:, batch_seq: nil, db: nil); end
  end
end
