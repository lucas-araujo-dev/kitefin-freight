# frozen_string_literal: true

# Soft delete (RF-4): the row stays; erp_version is the version that deleted it.
Sequel.migration do
  change do
    add_column :shipments, :deleted, TrueClass, null: false, default: false
  end
end
