# frozen_string_literal: true

require 'logger'
require 'sequel'

module Kitefin
  # Database connection and schema migrations.
  module DB
    DEFAULT_URL = 'postgres://kitefin@127.0.0.1:5433/kitefin'

    def self.connect(url = nil); end

    def self.migrate(db, logger: nil); end
  end
end
