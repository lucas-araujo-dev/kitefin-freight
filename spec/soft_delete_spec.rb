# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'support/throwaway_database'
require 'kitefin/processor'
require 'kitefin/raw_store'

RSpec.describe Kitefin::Processor, 'soft delete' do
  include_context 'with a throwaway database'

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def event(version, **fields)
    { event_id: "e-#{version}", version: version, shipment_key: 'KF-1', status: 'created',
      amount: '10.00' }.merge(fields)
  end

  def ingest(version, **fields)
    raw_id = Kitefin::RawStore.append(source: 'erp', payload: JSON.generate(event(version, **fields)), db: db)
    described_class.process(raw_id, db: db, logger: Logger.new(nil))
  end

  def shipment
    db[:shipments].first(shipment_key: 'KF1')
  end

  { 'a deletion' => { deleted: true }, 'a cancellation' => { status: 'cancelled' } }.each do |name, mark|
    it "keeps the row, marked at its version, after #{name}" do
      ingest(3)

      expect(ingest(5, **mark)).to eq(:applied)
      expect(shipment).to include(deleted: true, erp_version: 5, amount: BigDecimal('10'))
    end

    it "stays deleted when an older event arrives after #{name}" do
      expect(ingest(5, **mark)).to eq(:applied)

      expect(ingest(4)).to eq(:stale)
      expect(shipment).to include(deleted: true, erp_version: 5)
    end
  end

  it 'ends in the same state whatever the arrival order' do
    ingest(3)
    ingest(5, deleted: true)
    in_order = shipment
    db[:shipments].delete
    db[:processed_events].delete

    ingest(5, deleted: true)
    ingest(3)

    expect(in_order).to include(deleted: true)
    expect(shipment).to eq(in_order)
  end

  it 'restores a shipment only through a newer version' do
    ingest(5, deleted: true)

    expect(ingest(6, deleted: false)).to eq(:applied)
    expect(shipment).to include(deleted: false, erp_version: 6)
  end

  it 'refuses a deletion mark that is not a boolean' do
    expect { ingest(1, deleted: 'false') }.to raise_error(described_class::InvalidDelivery)
    expect(shipment).to be_nil
  end
end
