# frozen_string_literal: true

module Kitefin
  # The only way records are joined: exact match of the normalized key (RF-7).
  module ShipmentKey
    # Ignores case and punctuation. Leading zeros and accents are significant,
    # whether the accent arrives composed or as a separate mark.
    def self.normalize(key)
      key.unicode_normalize(:nfkc).upcase.gsub(/[^\p{Alnum}\p{M}]/, '')
    end
  end
end
