# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'stringio'
require 'support/throwaway_database'
require 'kitefin/processor'
require 'kitefin/raw_store'

RSpec.describe Kitefin::Processor, 'adversarial' do
  include_context 'with a throwaway database'

  let(:log) { StringIO.new }

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def json(**fields)
    JSON.generate({ event_id: 'e-1', version: 1, shipment_key: 'KF-1', status: 'created' }.merge(fields))
  end

  def deliver(payload)
    Kitefin::RawStore.append(source: 'erp', payload: payload, db: db)
  end

  def process(raw_id, on: db)
    described_class.process(raw_id, db: on, logger: Logger.new(log))
  end

  def refused(payload)
    expect { process(deliver(payload)) }.to raise_error(described_class::InvalidDelivery)
    expect(db[:processed_events].count).to eq(0)
  end

  %w[event_id status shipment_key].each do |field|
    it "A-1 refuses a lone surrogate in #{field}" do
      refused(json.sub(%("#{field}":"), %("#{field}":"\\ud800)))
    end
  end

  %i[event_id shipment_key].each do |field|
    it "A-2 refuses a #{field} too long to index" do
      refused(json(field => Random.new(1).bytes(6000).unpack1('H*')))
    end
  end

  it 'A-3 refuses year zero' do
    refused(json(shipped_on: '0000-01-01'))
  end

  it 'A-4 keeps accented keys apart in decomposed form' do
    process(deliver(json(shipment_key: "KF-E\u0301")))
    process(deliver(json(event_id: 'e-2', shipment_key: 'KF-E')))
    expect(db[:shipments].count).to eq(2)
  end

  it 'A-5 joins composed and decomposed forms of one key' do
    process(deliver(json(shipment_key: "KF-\u00C9")))
    process(deliver(json(event_id: 'e-2', version: 2, shipment_key: "kf-e\u0301")))
    expect(db[:shipments].count).to eq(1)
  end

  it 'A-6 returns accepted values unchanged' do
    process(deliver(json(version: (2**63) - 1, amount: '-999999999999999.999999', status: " a'; --")))
    expect(db[:shipments].first).to include(erp_version: (2**63) - 1, status: " a'; --",
                                            amount: BigDecimal('-999999999999999.999999'))
  end

  it 'A-7 refuses missing and malformed raw ids' do
    [nil, -1, 999, '1 OR 1=1'].each do |id|
      expect { process(id) }.to raise_error(described_class::InvalidDelivery)
    end
  end

  it 'A-8 records nothing when the shipment write fails' do
    db.run('ALTER TABLE shipments ADD CONSTRAINT boom CHECK (false) NOT VALID')
    raw_id = deliver(json)
    expect { process(raw_id) }.to raise_error(Sequel::CheckConstraintViolation)
    expect(db[:processed_events].count).to eq(0)
    db.run('ALTER TABLE shipments DROP CONSTRAINT boom')
    expect(process(raw_id)).to eq(:applied)
  end

  def work(ids)
    own = Sequel.connect(server_url, database: name)
    ids.each { |id| process(id, on: own) }
    own.disconnect
    exit!(0)
  end

  # Four operating-system processes, each with its own connection.
  def in_processes(ids)
    [db, server].each(&:disconnect)
    pids = ids.each_slice((ids.size / 4.0).ceil).map { |slice| fork { work(slice) } }
    pids.map { |pid| Process.wait2(pid).last.success? }
  end

  it 'A-9 ends at the highest version with four processes' do
    ids = (1..80).to_a.shuffle(random: Random.new(7)).map { |v| deliver(json(event_id: "e-#{v}", version: v)) }
    expect(in_processes(ids)).to all(be(true))
    expect(db[:shipments].select_map(:erp_version)).to eq([80])
  end

  it 'A-10 applies one event_id once across keys and processes' do
    ids = (1..40).map { |n| deliver(json(shipment_key: "K#{n}")) }
    expect(in_processes(ids)).to all(be(true))
    expect(db[:shipments].count).to eq(1)
  end
end
