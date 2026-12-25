# frozen_string_literal: true

# Deliveries that could not be read (RF-8). A row with resolved_at null is open.
Sequel.migration do
  change do
    create_table(:quarantine) do
      Bignum :raw_id, primary_key: true
      String :source, text: true, null: false
      String :reason, text: true, null: false
      column :created_at, :timestamptz, null: false, default: Sequel::CURRENT_TIMESTAMP
      column :resolved_at, :timestamptz
    end
  end
end
