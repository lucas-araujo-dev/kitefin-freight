# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'stringio'
require 'support/throwaway_database'
require 'kitefin/processor'
require 'kitefin/quarantine'
require 'kitefin/raw_store'

RSpec.describe Kitefin::Quarantine do
  include_context 'with a throwaway database'

  let(:log) { StringIO.new }
  let(:logger) { Logger.new(log) }

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def event(key, **fields)
    { event_id: "e-#{key}", version: 1, shipment_key: key, status: 'created' }.merge(fields)
  end

  def renamed(key)
    event(key).except(:status).merge(state: 'secret-name')
  end

  def deliver(payload)
    Kitefin::RawStore.append(source: 'erp', payload: JSON.generate(payload), db: db)
  end

  def process(raw_id)
    Kitefin::Processor.process(raw_id, db: db, logger: logger)
  end

  def open_entries
    db[:quarantine].where(resolved_at: nil).order(:raw_id).all
  end

  def keys
    db[:shipments].select_order_map(:shipment_key)
  end

  # Stands for a corrected adapter that accepts the renamed field.
  def fix_the_cause
    allow(Kitefin::Sources::ERP).to receive(:parse).and_wrap_original do |parse, payload|
      parse.call(payload.sub('"state"', '"status"'))
    end
  end

  it 'quarantines a renamed field with its reason and an error log without payload content' do
    raw_id = deliver(renamed('A1'))

    expect(process(raw_id)).to eq(:quarantined)
    expect(open_entries).to contain_exactly(
      include(raw_id: raw_id, source: 'erp', reason: 'missing or invalid: status; unknown fields: 1')
    )
    expect(log.string).to match(/ERROR.*quarantined raw_id=#{raw_id} source="erp" reason="missing or invalid: status/)
    expect(log.string).not_to include('secret-name')
    expect(keys).to eq([])
  end

  it 'quarantines a renamed optional field instead of dropping its value' do
    expect(process(deliver(event('A1', value: '10.00')))).to eq(:quarantined)
    expect(open_entries).to contain_exactly(include(reason: 'unknown fields: 1'))
  end

  it 'applies the valid records of a mixed batch' do
    ids = [event('A1'), renamed('B2'), event('C3')].map { |payload| deliver(payload) }

    expect(ids.map { |id| process(id) }).to eq(%i[applied quarantined applied])
    expect(keys).to eq(%w[A1 C3])
  end

  it 'keeps one entry when a quarantined delivery is processed again' do
    raw_id = deliver(renamed('A1'))

    expect([process(raw_id), process(raw_id)]).to eq(%i[quarantined quarantined])
    expect(open_entries.size).to eq(1)
  end

  it 'applies the records on replay once the cause is fixed' do
    ids = [renamed('A1'), renamed('B2')].map { |payload| deliver(payload) }
    expect(ids.map { |id| process(id) }).to eq(%i[quarantined quarantined])
    fix_the_cause

    expect(described_class.replay(db: db, logger: logger)).to eq(applied: 2)
    expect(keys).to eq(%w[A1 B2])
    expect(open_entries).to eq([])
    expect(db[:quarantine].count).to eq(2)
  end

  it 'leaves still broken records in quarantine on replay' do
    process(deliver(renamed('A1')))

    expect(described_class.replay(db: db, logger: logger)).to eq(quarantined: 1)
    expect(open_entries.size).to eq(1)
  end
end
