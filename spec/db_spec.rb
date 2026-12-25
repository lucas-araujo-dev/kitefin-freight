# frozen_string_literal: true

require 'spec_helper'
require 'stringio'
require 'support/throwaway_database'

RSpec.describe Kitefin::DB do
  include_context 'with a throwaway database'

  let(:log) { StringIO.new }
  let(:logger) { Logger.new(log) }
  let(:latest) { Dir[File.join(Kitefin::DB::MIGRATIONS, '*.rb')].size }

  def snapshot
    {
      version: db.table_exists?(:schema_info) && db[:schema_info].get(:version),
      tables: db.tables.sort,
      extensions: db[:pg_extension].select_order_map(:extname)
    }
  end

  it 'connects to the database in DATABASE_URL' do
    connection = described_class.connect

    expect(connection).to be_a(Sequel::Database)
    expect(connection.get(Sequel.lit('1'))).to eq(1)
  ensure
    connection&.disconnect
  end

  it 'migrates an empty database and logs the outcome' do
    described_class.migrate(db, logger: logger)

    expect(snapshot).to include(version: latest, extensions: include('pg_trgm'))
    expect(log.string).to include("migrate done version=#{latest}")
  end

  it 'changes nothing when migrations run again' do
    described_class.migrate(db, logger: logger)
    before = snapshot

    described_class.migrate(db, logger: logger)

    expect(before[:version]).to eq(latest)
    expect(snapshot).to eq(before)
  end
end
