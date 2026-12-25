# frozen_string_literal: true

require 'spec_helper'
require 'stringio'
require 'kitefin/db'

RSpec.describe Kitefin::DB do
  # A throwaway database per example, so "migrates" is proven from an empty one.
  let(:server_url) { ENV.fetch('DATABASE_URL', Kitefin::DB::DEFAULT_URL) }
  let(:name) { "kitefin_spec_#{Process.pid}" }
  let(:server) { Sequel.connect(server_url) }
  let(:db) { Sequel.connect(server_url, database: name) }
  let(:log) { StringIO.new }
  let(:logger) { Logger.new(log) }

  before { server.run("CREATE DATABASE #{name}") }

  after do
    db.disconnect
    server.run("DROP DATABASE #{name} WITH (FORCE)")
    server.disconnect
  end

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

    expect(snapshot).to include(version: 1, extensions: include('pg_trgm'))
    expect(log.string).to include('migrate done version=1')
  end

  it 'changes nothing when migrations run again' do
    described_class.migrate(db, logger: logger)
    before = snapshot

    described_class.migrate(db, logger: logger)

    expect(before[:version]).to eq(1)
    expect(snapshot).to eq(before)
  end
end
