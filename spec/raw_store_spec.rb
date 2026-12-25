# frozen_string_literal: true

require 'spec_helper'
require 'support/throwaway_database'
require 'kitefin/raw_store'

RSpec.describe Kitefin::RawStore do
  include_context 'with a throwaway database'

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def append(payload, **options)
    described_class.append(source: 'erp', payload: payload, db: db, **options)
  end

  def row(id)
    db[:raw_deliveries].first(id: id)
  end

  def stored_bytes(id)
    row(id)[:payload].b
  end

  it 'stores a valid payload with its source and batch sequence' do
    id = append('{"event_id":"e-1"}', batch_seq: 42)

    expect(id).to be_a(Integer)
    expect(row(id)).to include(source: 'erp', batch_seq: 42)
    expect(stored_bytes(id)).to eq('{"event_id":"e-1"}')
  end

  it 'stores an invalid payload byte for byte' do
    payload = "{not json\r\n\x00\xFF\\x41 é".b

    id = append(payload)

    expect(id).to be_a(Integer)
    expect(stored_bytes(id)).to eq(payload)
  end

  it 'gives a duplicated payload a new row' do
    first = append('same')
    second = append('same')

    expect(second).to be_a(Integer)
    expect(second).not_to eq(first)
    expect([stored_bytes(first), stored_bytes(second)]).to eq(%w[same same])
  end

  it 'uses the default database when none is given' do
    allow(Kitefin::DB).to receive(:default).and_return(db)

    id = described_class.append(source: 'crm', payload: 'x')

    expect(id).to be_a(Integer)
    expect(row(id)).to include(source: 'crm', batch_seq: nil)
  end

  {
    'UPDATE' => ->(table) { table.update(source: 'changed') },
    'DELETE' => lambda(&:delete),
    'TRUNCATE' => lambda(&:truncate)
  }.each do |statement, run|
    it "refuses #{statement}" do
      id = append('kept')
      expect(id).to be_a(Integer)

      expect { run.call(db[:raw_deliveries]) }.to raise_error(Sequel::DatabaseError, /immutable/)
      expect(row(id)).to include(source: 'erp')
    end
  end

  it 'refuses changes even when the session skips ordinary triggers' do
    id = append('kept')
    expect(id).to be_a(Integer)

    db.transaction do
      db.run("SET LOCAL session_replication_role = 'replica'")
      expect { db[:raw_deliveries].delete }.to raise_error(Sequel::DatabaseError, /immutable/)
      raise Sequel::Rollback
    end
  end
end
