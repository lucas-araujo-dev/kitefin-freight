# frozen_string_literal: true

# CSV values are kept apart and only fill what ERP and CRM left empty (RF-6).
# Per field: the ERP or CRM value, else the non-empty one of the newest CSV batch.
consolidate = lambda do |versioned, column|
  "COALESCE(#{versioned}, (SELECT r.#{column} FROM csv_rows r WHERE r.shipment_key = s.shipment_key " \
    "AND r.#{column} IS NOT NULL ORDER BY r.batch_seq DESC, r.raw_id DESC LIMIT 1)) AS #{column}"
end
columns = { status: 's', shipped_on: 's', delivered_on: 's', amount: 's', contact: 'c', address: 'c' }
          .map { |column, table| consolidate.call("#{table}.#{column}", column) }
columns << consolidate.call('c.name', 'customer_name')

Sequel.migration do
  up do
    create_table(:csv_rows) do
      String :content_hash, text: true, primary_key: true
      Bignum :raw_id, null: false
      String :shipment_key, text: true, null: false, index: true
      Integer :batch_seq, null: false
      String :status, text: true
      Date :shipped_on
      Date :delivered_on
      BigDecimal :amount
      String :customer_name, text: true
      String :contact, text: true
      String :address, text: true
    end

    run 'CREATE VIEW consolidated_shipments AS SELECT s.shipment_key, s.deleted, ' \
        "#{columns.join(', ')} FROM shipments s LEFT JOIN customers c USING (shipment_key)"
  end

  down do
    drop_view(:consolidated_shipments)
    drop_table(:csv_rows)
  end
end
