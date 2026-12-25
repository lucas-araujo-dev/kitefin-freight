# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'support/throwaway_database'
require 'kitefin/processor'
require 'kitefin/raw_store'

RSpec.describe Kitefin::Processor, 'soft delete, adversarial' do
  include_context 'with a throwaway database'

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def deliver(version, id: "e-#{version}", **fields)
    event = { event_id: id, version: version, shipment_key: 'KF-1', status: 'created' }.merge(fields)
    Kitefin::RawStore.append(source: 'erp', payload: JSON.generate(event), db: db)
  end

  def process(raw_id)
    described_class.process(raw_id, db: db, logger: Logger.new(nil))
  end

  it 'A-1 refuses truthy values that are not booleans' do
    [0, 1, 'true', '', [], {}].each_with_index do |mark, n|
      expect { process(deliver(n, deleted: mark)) }.to raise_error(described_class::InvalidDelivery)
    end
    expect(db[:shipments].count).to eq(0)
  end

  it 'A-2 does not let deleted=false undo a cancelled status' do
    process(deliver(1, status: 'cancelled', deleted: false))

    expect(db[:shipments].first).to include(deleted: true)
  end

  it 'A-3 does not restore through a redelivered or equal-version event' do
    live = deliver(3)
    process(live)
    process(deliver(5, deleted: true))

    expect(process(live)).to eq(:duplicate)
    expect(process(deliver(5, id: 'other'))).to eq(:stale)
    expect(db[:shipments].first).to include(deleted: true, erp_version: 5)
  end

  it 'A-4 stays deleted when older events race the deletion' do
    ids = (1..20).map { |v| deliver(v) } << deliver(99, deleted: true)

    ids.shuffle(random: Random.new(3)).map { |id| Thread.new { process(id) } }.each(&:join)

    expect(db[:shipments].first).to include(deleted: true, erp_version: 99)
  end
end
