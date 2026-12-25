# frozen_string_literal: true

# CRM-owned fields live apart from shipments, so no source writes another's (RF-5).
Sequel.migration do
  change do
    create_table(:customers) do
      String :shipment_key, text: true, primary_key: true
      Bignum :crm_version, null: false
      String :crm_customer_id, text: true, null: false
      String :name, text: true, null: false
      String :contact, text: true
      String :address, text: true
    end

    # A row with resolved_at null waits for its shipment (RF-7).
    create_table(:pending_records) do
      Bignum :raw_id, primary_key: true
      String :source, text: true, null: false
      String :shipment_key, text: true, null: false, index: true
      column :created_at, :timestamptz, null: false, default: Sequel::CURRENT_TIMESTAMP
      column :resolved_at, :timestamptz
    end
  end
end
