# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'stringio'
require 'support/throwaway_database'
require 'kitefin/processor'
require 'kitefin/raw_store'

RSpec.describe Kitefin::Quarantine, 'adversarial' do
  include_context 'with a throwaway database'

  let(:log) { StringIO.new }

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def json(**fields)
    JSON.generate({ event_id: 'e-1', version: 1, shipment_key: 'KF-1', status: 'created' }.merge(fields))
  end

  def deliver(payload, source: 'erp')
    Kitefin::RawStore.append(source: source, payload: payload, db: db)
  end

  def process(raw_id)
    Kitefin::Processor.process(raw_id, db: db, logger: Logger.new(log))
  end

  %w[event_id status shipment_key shipped_on delivered_on amount].each do |field|
    it "A-1 quarantines a lone surrogate in #{field}" do
      payload = json(shipped_on: nil, delivered_on: nil, amount: nil)
                .sub(/"#{field}":("[^"]*"|null)/, %("#{field}":"\\\\ud800"))

      expect(payload).to include('\\ud800')
      expect(process(deliver(payload))).to eq(:quarantined)
    end
  end

  it 'A-2 keeps the reason and the log free of payload keys, however many' do
    keys = (1..5000).to_h { |n| ["secret-#{n}", n] }

    expect(process(deliver(JSON.generate(keys)))).to eq(:quarantined)
    expect(db[:quarantine].get(:reason)).to end_with('unknown fields: 5000')
    expect(log.string).not_to include('secret-')
  end

  it 'A-3 quarantines nesting too deep to parse' do
    expect(process(deliver('[' * 100_000))).to eq(:quarantined)
  end

  it 'A-4 cannot forge a log line through the source' do
    process(deliver(json, source: "x\nERROR forged"))

    expect(log.string.lines.grep(/\AERROR forged/)).to eq([])
    expect(db[:quarantine].count).to eq(1)
  end

  it 'A-5 keeps one entry when workers process the same delivery at once' do
    raw_id = deliver('{')

    outcomes = Array.new(8) { Thread.new { process(raw_id) } }.map(&:value)

    expect(outcomes).to all(eq(:quarantined))
    expect(db[:quarantine].count).to eq(1)
  end

  it 'A-6 does not record the event_id, so a corrected redelivery applies' do
    process(deliver(json(extra: 1)))

    expect(process(deliver(json))).to eq(:applied)
  end
end
