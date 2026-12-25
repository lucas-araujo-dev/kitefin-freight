# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'stringio'
require 'support/throwaway_database'
require 'kitefin/processor'
require 'kitefin/raw_store'

RSpec.describe Kitefin::Processor do
  include_context 'with a throwaway database'

  let(:log) { StringIO.new }

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def event(**fields)
    { event_id: 'e-1', version: 1, shipment_key: 'KF-001', status: 'created',
      shipped_on: '2026-12-01', delivered_on: nil, amount: '120.50' }.merge(fields)
  end

  def deliver(payload, source: 'erp')
    payload = JSON.generate(payload) unless payload.is_a?(String)
    Kitefin::RawStore.append(source: source, payload: payload, db: db)
  end

  def process(raw_id)
    described_class.process(raw_id, db: db, logger: Logger.new(log))
  end

  def ingest(**fields)
    process(deliver(event(**fields)))
  end

  def shipments
    db[:shipments].order(:shipment_key).all
  end

  it 'creates a shipment from a new ERP event and logs the outcome' do
    raw_id = deliver(event)

    expect(process(raw_id)).to eq(:applied)
    expect(shipments).to contain_exactly(
      include(shipment_key: 'KF001', erp_version: 1, status: 'created',
              shipped_on: Date.new(2026, 12, 1), delivered_on: nil, amount: BigDecimal('120.50'))
    )
    expect(log.string).to include("raw_id=#{raw_id}", 'outcome=applied')
  end

  it 'applies a newer version over an older one' do
    ingest
    result = ingest(event_id: 'e-2', version: 2, status: 'delivered', delivered_on: '2026-12-03')

    expect(result).to eq(:applied)
    expect(shipments).to contain_exactly(include(erp_version: 2, status: 'delivered'))
  end

  it 'has no effect when an event_id is repeated, even with other content' do
    expect(ingest).to eq(:applied)
    before = shipments

    expect(ingest(version: 9, status: 'changed')).to eq(:duplicate)
    expect(ingest(shipment_key: 'KF-999')).to eq(:duplicate)
    expect(shipments).to eq(before)
  end

  it 'ignores a version that is not newer than the applied one' do
    expect(ingest(event_id: 'e-3', version: 3)).to eq(:applied)
    before = shipments

    expect(ingest(event_id: 'e-2', version: 2, status: 'old')).to eq(:stale)
    expect(ingest(event_id: 'e-4', version: 3, status: 'tie')).to eq(:stale)
    expect(shipments).to eq(before)
  end

  it 'joins keys that differ only in formatting' do
    ['KF-001', ' kf 001 ', 'kf/00.1'].each.with_index(1) do |key, n|
      expect(ingest(event_id: "e-#{n}", version: n, shipment_key: key)).to eq(:applied)
    end
    expect(ingest(event_id: 'e-9', shipment_key: 'KF-1')).to eq(:applied)

    expect(shipments.map { |row| row[:shipment_key] }).to eq(%w[KF001 KF1])
  end

  it 'makes a concurrent delivery of the same key wait, then orders it by version' do
    newer = deliver(event(event_id: 'e-3', version: 3))
    older = deliver(event(event_id: 'e-2', version: 2, status: 'old'))
    other = nil

    db.transaction do
      expect(process(newer)).to eq(:applied)
      other = Thread.new { process(older) }
      sleep 0.01 while other.alive? && db[:pg_locks].where(granted: false).empty?
      expect(other).to be_alive
    end

    expect(other.value).to eq(:stale)
    expect(shipments).to contain_exactly(include(erp_version: 3, status: 'created'))
  end

  {
    'broken JSON' => '{"event_id": "secret-name"',
    'a JSON array' => '[]',
    'invalid UTF-8' => "{\"event_id\":\"\xFF\"}".b,
    'a missing event_id' => { event_id: nil },
    'a fractional version' => { version: 3.7 },
    'a key with no letters or digits' => { shipment_key: ' - ' },
    'a missing status' => { status: nil },
    'a relative date' => { shipped_on: 'today' },
    'an amount that is not a decimal' => { amount: 'NaN' }
  }.each do |name, broken|
    it "refuses #{name} without writing or echoing the payload" do
      raw_id = deliver(broken.is_a?(Hash) ? event(**broken) : broken)

      expect { process(raw_id) }.to raise_error(described_class::InvalidDelivery) { |error|
        expect(error.message).not_to include('secret-name')
        expect(error.cause).to be_nil
      }
      expect(shipments).to eq([])
      expect(db[:processed_events].count).to eq(0)
    end
  end

  it 'refuses a source it does not handle' do
    raw_id = deliver(event, source: 'crm')

    expect { process(raw_id) }.to raise_error(described_class::InvalidDelivery)
    expect(shipments).to eq([])
  end
end
