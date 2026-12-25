# frozen_string_literal: true

require 'logger'
require 'sequel'

Sequel.extension :migration

module Kitefin
  # Database connection and schema migrations.
  module DB
    # No password: the local Compose database trusts connections from localhost.
    DEFAULT_URL = 'postgres://kitefin@127.0.0.1:5433/kitefin'
    MIGRATIONS = File.expand_path('../../db/migrate', __dir__)

    def self.connect(url = ENV.fetch('DATABASE_URL', DEFAULT_URL))
      Sequel.connect(url)
    end

    # Shared connection, so callers can join one transaction.
    def self.default
      @default ||= connect
    end

    def self.migrate(db, logger: Logger.new($stderr))
      logger.info('migrate start')
      Sequel::Migrator.run(db, MIGRATIONS)
      logger.info("migrate done version=#{db[:schema_info].get(:version)}")
    end
  end
end
