# frozen_string_literal: true

# Derived state: replay can rebuild both tables from raw_deliveries.
Sequel.migration do
  change do
    create_table(:shipments) do
      String :shipment_key, text: true, primary_key: true
      Bignum :erp_version, null: false
      String :status, text: true, null: false
      Date :shipped_on
      Date :delivered_on
      BigDecimal :amount
    end

    create_table(:processed_events) do
      String :source, text: true, null: false
      String :event_id, text: true, null: false
      primary_key %i[source event_id]
    end
  end
end
