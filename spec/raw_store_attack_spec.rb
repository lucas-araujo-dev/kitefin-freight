# frozen_string_literal: true

require 'spec_helper'
require 'support/throwaway_database'
require 'kitefin/raw_store'

RSpec.describe Kitefin::RawStore, 'adversarial' do
  include_context 'with a throwaway database'

  before { Kitefin::DB.migrate(db, logger: Logger.new(nil)) }

  def append(**args)
    described_class.append(source: 'erp', payload: 'x', db: db, **args)
  end

  {
    'A-7 fractional batch_seq' => { batch_seq: 3.7 },
    'A-8 textual batch_seq' => { batch_seq: ' 12 ' },
    'A-14 numeric source' => { source: 5 }
  }.each do |name, args|
    it "#{name} is refused instead of coerced" do
      expect { append(**args) }.to raise_error(ArgumentError)
      expect(db[:raw_deliveries].count).to eq(0)
    end
  end

  it 'A-11 refuses an upsert that rewrites a row' do
    id = append

    expect do
      db[:raw_deliveries].insert_conflict(target: :id, update: { source: 'z' })
                         .insert(id: id, source: 'erp', payload: Sequel.blob('new'))
    end.to raise_error(Sequel::DatabaseError, /immutable/)
  end

  it 'A-12 refuses MERGE and TRUNCATE CASCADE' do
    append

    ['MERGE INTO raw_deliveries r USING (SELECT 1) s ON true WHEN MATCHED THEN DELETE',
     'TRUNCATE raw_deliveries CASCADE'].each do |sql|
      expect { db.run(sql) }.to raise_error(Sequel::DatabaseError, /immutable/)
    end
  end
end
