# frozen_string_literal: true

module Kitefin
  # The only way records are joined: exact match of the normalized key (RF-7).
  module ShipmentKey
    # Ignores case and punctuation. Leading zeros are significant.
    def self.normalize(key)
      key.upcase.gsub(/[^\p{Alnum}]/, '')
    end
  end
end
