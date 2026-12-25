# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'tmpdir'
require 'support/throwaway_database'
require 'kitefin/processor'

RSpec.describe Kitefin::Processor, 'CSV, adversarial' do
  include_context 'with a throwaway database'

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def store(body, name: 'shipments_000001.csv')
    Dir.mktmpdir do |dir|
      File.binwrite(File.join(dir, name), body)
      Kitefin::Sources::CSV.load(File.join(dir, name), db: db)
    end
  end

  def process(raw_id)
    described_class.process(raw_id, db: db, logger: Logger.new(nil))
  end

  def run(body, **options)
    store(body, **options).map { |id| process(id) }
  end

  it 'A-1 refuses a repeated column instead of dropping a value' do
    expect(run("shipment_key,amount,amount\nK1,1,2\n")).to eq([:quarantined])
    expect(db[:csv_rows].count).to eq(0)
  end

  it 'A-2 treats a quoted empty cell as a gap' do
    expect(run(%(shipment_key,amount,contact\n"K1","","  "\n))).to eq([:pending])
    expect(db[:csv_rows].first).to include(amount: nil, contact: nil)
  end

  it 'A-3 reads a BOM and CRLF export, and sees a requoted resend as the same row' do
    expect(run("\uFEFFshipment_key,amount\r\nK1,5\r\n".b)).to eq([:pending])
    expect(run(%("shipment_key","amount"\n" k-1 ","5"\n))).to eq([:duplicate])
  end

  it 'A-4 refuses a batch number the database cannot hold, storing nothing' do
    expect { store("shipment_key\nK1\n", name: 'shipments_99999999999.csv') }.to raise_error(ArgumentError)
    expect(db[:raw_deliveries].count).to eq(0)
  end

  it 'A-5 quarantines hostile bytes' do
    expect(run("shipment_key,contact\nK1,\xFF\nK2,a\x00b\n".b)).to eq(%i[quarantined quarantined])
  end

  it 'A-6 applies one row once across concurrent workers' do
    ids = store("shipment_key,amount\n#{"K1,5\n" * 8}")

    outcomes = ids.map { |id| Thread.new { process(id) } }.map(&:value)

    expect(outcomes.tally).to eq(pending: 1, duplicate: 7)
  end
end
