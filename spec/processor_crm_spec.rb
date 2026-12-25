# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'support/throwaway_database'
require 'kitefin/processor'
require 'kitefin/raw_store'

RSpec.describe Kitefin::Processor, 'CRM' do
  include_context 'with a throwaway database'

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def crm(version = 1, **fields)
    { event_id: "c-#{version}", version: version, shipment_key: 'KF-1', customer_id: 'cus-1',
      name: 'Ana', contact: 'ana@example.test', address: 'Rua 1' }.merge(fields)
  end

  def erp(version = 1, **fields)
    { event_id: "e-#{version}", version: version, shipment_key: 'kf 1', status: 'in_transit' }.merge(fields)
  end

  def ingest(payload, source: 'crm')
    raw_id = Kitefin::RawStore.append(source: source, payload: JSON.generate(payload), db: db)
    described_class.process(raw_id, db: db, logger: Logger.new(nil))
  end

  def create_shipment(**fields)
    ingest(erp(**fields), source: 'erp')
  end

  def customer
    db[:customers].first(shipment_key: 'KF1')
  end

  def pending
    db[:pending_records].where(resolved_at: nil).all
  end

  it 'writes only CRM fields, leaving the ERP status' do
    create_shipment

    expect(ingest(crm(status: 'delivered'))).to eq(:applied)
    expect(customer).to include(crm_version: 1, crm_customer_id: 'cus-1', name: 'Ana',
                                contact: 'ana@example.test', address: 'Rua 1')
    expect(db[:shipments].first).to include(status: 'in_transit', erp_version: 1)
  end

  it 'holds a record for an unknown shipment without creating it' do
    expect(ingest(crm)).to eq(:pending)
    expect(pending).to contain_exactly(include(source: 'crm', shipment_key: 'KF1'))
    expect([db[:shipments].count, db[:customers].count]).to eq([0, 0])
  end

  it 'applies the newest pending record when the ERP creates the shipment' do
    expect([ingest(crm(2, name: 'Bia')), ingest(crm(1))]).to eq(%i[pending pending])

    expect(create_shipment).to eq(:applied)
    expect(customer).to include(crm_version: 2, name: 'Bia')
    expect(pending).to eq([])
  end

  it 'has no effect on a repeated event, applied or pending' do
    expect(ingest(crm)).to eq(:pending)
    expect(ingest(crm)).to eq(:duplicate)
    create_shipment

    expect(ingest(crm(name: 'Other'))).to eq(:duplicate)
    expect(customer).to include(name: 'Ana')
  end

  it 'ignores an older or equal CRM version' do
    create_shipment
    expect(ingest(crm(3))).to eq(:applied)

    expect(ingest(crm(2, name: 'Old'))).to eq(:stale)
    expect(ingest(crm(3, event_id: 'c-tie', name: 'Tie'))).to eq(:stale)
    expect(customer).to include(crm_version: 3, name: 'Ana')
  end

  it 'does not compare versions or event ids across sources' do
    create_shipment(version: 9, event_id: 'same')

    expect(ingest(crm(1, event_id: 'same'))).to eq(:applied)
  end

  it 'quarantines a renamed field instead of dropping its value' do
    expect(ingest(crm(phone: '555'))).to eq(:quarantined)
    expect(db[:quarantine].get(:reason)).to eq('unknown fields: 1')
  end

  { 'a missing name' => { name: nil }, 'a numeric address' => { address: 5 } }.each do |name, broken|
    it "refuses #{name} without writing" do
      expect(ingest(crm(**broken))).to eq(:quarantined)
      expect(db[:processed_events].count).to eq(0)
    end
  end
end
