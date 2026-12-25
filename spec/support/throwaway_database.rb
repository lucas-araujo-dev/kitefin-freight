# frozen_string_literal: true

require 'kitefin/db'

# A database created and dropped around each example (R-TST-003).
RSpec.shared_context 'with a throwaway database' do
  let(:server_url) { ENV.fetch('DATABASE_URL', Kitefin::DB::DEFAULT_URL) }
  let(:name) { "kitefin_spec_#{Process.pid}" }
  let(:server) { Sequel.connect(server_url) }
  let(:db) { Sequel.connect(server_url, database: name) }

  before { server.run("CREATE DATABASE #{name}") }

  after do
    db.disconnect
    server.run("DROP DATABASE #{name} WITH (FORCE)")
    server.disconnect
  end
end
