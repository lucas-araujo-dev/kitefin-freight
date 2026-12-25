# frozen_string_literal: true

# Raw store (RF-1): deliveries are only ever inserted.
Sequel.migration do
  up do
    create_table(:raw_deliveries) do
      primary_key :id, type: :Bignum
      String :source, text: true, null: false
      # bytea, not text: a broken payload may hold NUL or invalid UTF-8.
      column :payload, :bytea, null: false
      Integer :batch_seq
      column :received_at, :timestamptz, null: false, default: Sequel::CURRENT_TIMESTAMP
    end

    run <<~SQL
      CREATE FUNCTION raw_deliveries_refuse_change() RETURNS trigger LANGUAGE plpgsql AS $$
      BEGIN
        RAISE EXCEPTION 'raw_deliveries is immutable: % refused', TG_OP;
      END
      $$;

      CREATE TRIGGER raw_deliveries_immutable
        BEFORE UPDATE OR DELETE OR TRUNCATE ON raw_deliveries
        FOR EACH STATEMENT EXECUTE FUNCTION raw_deliveries_refuse_change();

      -- ALWAYS: also fires when session_replication_role is 'replica'.
      ALTER TABLE raw_deliveries ENABLE ALWAYS TRIGGER raw_deliveries_immutable;
    SQL
  end

  down do
    drop_table(:raw_deliveries)
    run 'DROP FUNCTION raw_deliveries_refuse_change()'
  end
end
