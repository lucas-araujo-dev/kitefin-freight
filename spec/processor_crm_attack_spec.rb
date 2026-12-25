# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'stringio'
require 'support/throwaway_database'
require 'kitefin/processor'
require 'kitefin/raw_store'

RSpec.describe Kitefin::Processor, 'CRM, adversarial' do
  include_context 'with a throwaway database'

  let(:log) { StringIO.new }

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def deliver(source, **fields)
    base = { event_id: 'x-1', version: 1, shipment_key: 'K1' }
    own = source == 'crm' ? { customer_id: 'c1', name: 'secret-name' } : { status: 'created' }
    Kitefin::RawStore.append(source: source, payload: JSON.generate(base.merge(own, fields)), db: db)
  end

  def process(raw_id)
    described_class.process(raw_id, db: db, logger: Logger.new(log))
  end

  it 'A-1 loses no record when the CRM races the creation of its shipment' do
    ids = (1..30).flat_map do |n|
      %w[crm erp].map { |source| deliver(source, shipment_key: "K#{n}", event_id: "r-#{n}") }
    end

    ids.shuffle(random: Random.new(5)).each_slice(8) { |s| s.map { |id| Thread.new { process(id) } }.each(&:join) }

    expect(db[:customers].count).to eq(30)
    expect(db[:pending_records].where(resolved_at: nil).count).to eq(0)
  end

  it 'A-2 ignores ERP fields sent by the CRM' do
    process(deliver('erp'))
    before = db[:shipments].all

    expect(process(deliver('crm', status: 'cancelled', amount: '0', deleted: true))).to eq(:applied)
    expect(db[:shipments].all).to eq(before)
  end

  it 'A-3 keeps personal data out of the log, on success and failure' do
    process(deliver('crm'))
    process(deliver('erp'))
    db.drop_table(:customers, cascade: true)

    expect { process(deliver('crm', event_id: 'x-2', version: 2)) }.to raise_error(Sequel::DatabaseError)
    expect(log.string).to include('process failed')
    expect(log.string).not_to include('secret-name')
  end

  it 'A-4 keeps the record pending when applying it fails' do
    process(deliver('crm'))
    db.run('ALTER TABLE customers ADD CONSTRAINT boom CHECK (false) NOT VALID')
    shipment = deliver('erp')

    expect { process(shipment) }.to raise_error(Sequel::CheckConstraintViolation)
    expect([db[:shipments].count, db[:pending_records].where(resolved_at: nil).count]).to eq([0, 1])
  end
  it 'A-5 turns a replayed CRM record into a pending one, then applies it' do
    raw_id = deliver('crm', nickname: 'x')
    expect(process(raw_id)).to eq(:quarantined)
    allow(Kitefin::Sources::CRM).to receive(:parse).and_wrap_original do |parse, payload|
      parse.call(payload.sub(',"nickname":"x"', ''))
    end

    expect(Kitefin::Quarantine.replay(db: db, logger: Logger.new(log))).to eq(pending: 1)
    expect(process(deliver('erp'))).to eq(:applied)
    expect(db[:customers].count).to eq(1)
    expect(log.string).not_to include('secret-name')
  end
end
