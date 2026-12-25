# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'tmpdir'
require 'support/throwaway_database'
require 'kitefin/processor'
require 'kitefin/raw_store'
require 'kitefin/sources/csv'

RSpec.describe Kitefin::Processor, 'CSV' do
  include_context 'with a throwaway database'

  let(:header) { 'shipment_key,status,shipped_on,delivered_on,amount,customer_name,contact,address' }

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def process(raw_id)
    described_class.process(raw_id, db: db, logger: Logger.new(nil))
  end

  def load_batch(seq, *lines, header: self.header)
    Dir.mktmpdir do |dir|
      path = File.join(dir, format('shipments_%06d.csv', seq))
      File.write(path, "#{[header, *lines].join("\n")}\n")
      Kitefin::Sources::CSV.load(path, db: db).map { |id| process(id) }
    end
  end

  def ingest(source, **fields)
    payload = JSON.generate({ event_id: 'e-1', version: 1, shipment_key: 'KF-1' }.merge(fields))
    process(Kitefin::RawStore.append(source: source, payload: payload, db: db))
  end

  def shipment(**fields)
    ingest('erp', status: 'in_transit', **fields)
  end

  def state
    db[:consolidated_shipments].first(shipment_key: 'KF1')
  end

  it 'fills the gaps left by the versioned sources' do
    shipment

    expect(load_batch(1, 'kf 1,,2026-12-01,,10.50,Ana,a@example.test,"Rua 1, 2"')).to eq([:applied])
    expect(state).to include(status: 'in_transit', shipped_on: Date.new(2026, 12, 1),
                             amount: BigDecimal('10.5'), customer_name: 'Ana', address: 'Rua 1, 2')
  end

  it 'never overwrites an ERP or CRM value, whichever arrives first' do
    load_batch(1, 'KF-1,delivered,,,99,Other,,')
    shipment(amount: '10')
    ingest('crm', customer_id: 'c-1', name: 'Ana')

    expect(state).to include(status: 'in_transit', amount: BigDecimal('10'), customer_name: 'Ana')
  end

  it 'has no effect when a row is resent, even in a newer batch' do
    shipment
    load_batch(1, 'KF-1,,,,10,,,')
    load_batch(2, 'KF-1,,,,20,,,')

    expect(load_batch(3, 'KF-1,,,,10,,,')).to eq([:duplicate])
    expect(state).to include(amount: BigDecimal('20'))
    expect(db[:csv_rows].count).to eq(2)
  end

  it 'does not regress values when an older batch loads' do
    shipment
    load_batch(7, 'KF-1,,,,70,,,')

    expect(load_batch(6, 'KF-1,,2026-12-02,,60,,,')).to eq([:applied])
    expect(state).to include(amount: BigDecimal('70'), shipped_on: Date.new(2026, 12, 2))
  end

  it 'holds a row for an unknown shipment until the ERP creates it' do
    expect(load_batch(1, 'KF-1,,,,10,,,')).to eq([:pending])
    expect(db[:pending_records].where(resolved_at: nil, source: 'csv').count).to eq(1)
    expect(state).to be_nil

    shipment

    expect(state).to include(amount: BigDecimal('10'))
    expect(db[:pending_records].where(resolved_at: nil).count).to eq(0)
  end

  it 'quarantines the rows of a file with a renamed column' do
    renamed = header.sub('amount', 'value')

    expect(load_batch(1, 'KF-1,,,,10,,,', 'KF-2,,,,20,,,', header: renamed)).to eq(%i[quarantined quarantined])
    expect(db[:quarantine].select_map(:reason).uniq).to eq(['unknown fields: 1'])
    expect(db[:csv_rows].count).to eq(0)
  end

  it 'quarantines a broken row without stopping the valid ones' do
    outcomes = load_batch(1, 'KF-1,,,,abc,,,', 'KF-2,,,', '"KF-3,,,,1,,,', 'KF-4,,,,1,,,')

    expect(outcomes).to eq(%i[quarantined quarantined quarantined pending])
  end

  it 'refuses a file name without a batch sequence, storing nothing' do
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'shipments.csv')
      File.write(path, "#{header}\n")

      expect { Kitefin::Sources::CSV.load(path, db: db) }.to raise_error(ArgumentError)
      expect(db[:raw_deliveries].count).to eq(0)
    end
  end
end
