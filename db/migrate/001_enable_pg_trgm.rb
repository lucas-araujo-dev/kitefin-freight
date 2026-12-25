# frozen_string_literal: true

# Trigram similarity for customer resolution (ADR 0001).
Sequel.migration do
  up { run 'CREATE EXTENSION IF NOT EXISTS pg_trgm' }
  down { run 'DROP EXTENSION IF EXISTS pg_trgm' }
end
