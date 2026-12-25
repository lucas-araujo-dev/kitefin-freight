---
scope: repo
origin: code
criticality: alta
criticality_reason: 'Irreversible ERP publication, customer personal data and zero false links (docs/product/reliable-shipment-state.md#rf-9, #rf-5, #rf-10)'
updated: 2026-12-25
overrides: []
---

# Rules — repo

A replayable ingestion pipeline that builds one shipment state. What matters most: no lost events,
no duplicate effects, no out-of-order updates.

> Only R-ARQ-001, R-SEG-004, R-SEG-005, R-SEG-006, R-TST-001 and R-TST-003 have code behind them
> (card #1). The other rules still come from the PRD, ADR 0001 and team decisions, and their spec
> paths come from the planned cards. Add `file:line` evidence as that code is merged.

## Architecture

### R-ARQ-001 — Use plain Ruby with Sequel and `pg`; no web framework and no external message broker
- **Level:** MUST
- **Why:** the PostgreSQL outbox covers delivery; a pipeline without a web interface needs no framework.
- **Verification:** `git grep --untracked -nE "gem ['\"](rails|sinatra|hanami|bunny|ruby-kafka|sidekiq)['\"]" -- Gemfile` → empty.
- **Evidence:** `docs/product/reliable-shipment-state.md § 9`, `docs/adr/0001-architecture.md § Decision`, `Gemfile:7-8`

## Data

### R-DAD-001 — Store every delivery unmodified in the raw store before processing it
- **Level:** MUST
- **Why:** replay is only possible if nothing is lost.
- **Verification:** test — `bundle exec rspec spec/raw_store_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-1`

### R-DAD-002 — Never `UPDATE` or `DELETE` raw deliveries
- **Level:** MUST
- **Why:** the raw store is the source of truth.
- **Verification:** test — `bundle exec rspec spec/raw_store_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-1`, `docs/product/reliable-shipment-state.md § 9` (RT-2)

### R-DAD-003 — A repeated `event_id` produces no effect
- **Level:** MUST
- **Why:** sources redeliver.
- **Verification:** test — `bundle exec rspec spec/processor_erp_spec.rb`, `processor_crm`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-2`

### R-DAD-004 — Order only by `version` within one source; never by timestamp, never across sources
- **Level:** MUST
- **Why:** events arrive late and clocks disagree.
- **Verification:** test — `bundle exec rspec spec/processor_erp_spec.rb`; review — no time column or value decides what is applied.
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-3`

### R-DAD-005 — Delete as a versioned soft delete
- **Level:** MUST
- **Why:** an older event must not bring a record back.
- **Verification:** test — `bundle exec rspec spec/soft_delete_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-4`

### R-DAD-006 — A source never writes a field owned by another source
- **Level:** MUST
- **Why:** ERP owns status, dates, amounts and cancellation; CRM owns customer name, contact and address.
- **Verification:** test — `bundle exec rspec spec/processor_crm_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-5`

### R-DAD-007 — CSV only fills gaps; identify rows by content and order batches by the sequence in the file name
- **Level:** MUST
- **Why:** CSV has no `event_id` or `version`.
- **Verification:** test — `bundle exec rspec spec/processor_csv_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-6`, `docs/adr/0001-architecture.md § Decision`

### R-DAD-008 — Only the ERP creates shipments; join records only by exact normalized key
- **Level:** MUST
- **Why:** a wrong join corrupts two shipments.
- **Verification:** test — `bundle exec rspec spec/processor_erp_spec.rb`, `processor_crm`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-7`

### R-DAD-009 — Process each delivery in one transaction, holding a lock on the shipment key
- **Level:** MUST
- **Why:** concurrent deliveries must not interleave.
- **Verification:** review — every write path of a delivery is inside one transaction that takes the lock.
- **Evidence:** `docs/adr/0001-architecture.md § Decision`

### R-DAD-010 — Replay keeps raw deliveries, human decisions and the outbox, and publishes nothing again
- **Level:** MUST
- **Why:** replay must not duplicate effects.
- **Verification:** test — `bundle exec rspec spec/replay_spec.rb`, `outbox`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-1`, `docs/adr/0001-architecture.md § Decision`

## Errors

### R-ERR-001 — Quarantine a broken record with its reason, without stopping valid records
- **Level:** MUST
- **Why:** one renamed column must not halt ingestion.
- **Verification:** test — `bundle exec rspec spec/quarantine_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-8`

## Integrations

### R-INT-001 — Commit a change and its pending publication in the same transaction
- **Level:** MUST
- **Why:** otherwise publications are lost or invented.
- **Verification:** test — `bundle exec rspec spec/outbox_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-9`, `docs/product/reliable-shipment-state.md § 9` (RT-3)

### R-INT-002 — Retry publication with exponential backoff and jitter; dead-letter after 5 attempts
- **Level:** MUST
- **Why:** a failing ERP must not be hammered or forgotten.
- **Verification:** test — `bundle exec rspec spec/publisher_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-9`, `docs/product/reliable-shipment-state.md § 9` (RT-3)

### R-INT-003 — Never publish back to the ERP a change received from it
- **Level:** MUST
- **Why:** echo creates loops.
- **Verification:** test — `bundle exec rspec spec/outbox_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-9`

### R-INT-004 — Make publication idempotent on origin raw delivery plus entity
- **Level:** MUST
- **Why:** a resend must apply once.
- **Verification:** test — `bundle exec rspec spec/outbox_spec.rb`, `publisher`
- **Evidence:** `docs/adr/0001-architecture.md § Decision`

## Security

### R-SEG-001 — Link customers automatically only on exact match or with a safe margin; otherwise queue for review
- **Level:** MUST
- **Why:** the target is zero false links.
- **Verification:** test — `bundle exec rspec spec/resolution_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-10`

### R-SEG-002 — Keep human review decisions across replays
- **Level:** MUST
- **Why:** a rejected link must stay rejected.
- **Verification:** test — `bundle exec rspec spec/review_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-10`

### R-SEG-003 — The MCP server connects with a read-only database role
- **Level:** MUST
- **Why:** agents must not be able to change data.
- **Verification:** test — `bundle exec rspec spec/mcp_server_spec.rb`
- **Evidence:** `docs/product/reliable-shipment-state.md#rf-11`, `docs/adr/0001-architecture.md § Decision`

### R-SEG-004 — Never log personal data, passwords or tokens
- **Level:** MUST
- **Why:** logs are widely readable.
- **Verification:** review — no log call in the diff includes customer name, contact, address, payload or secret.
- **Evidence:** `docs/agents/observability.md § Never log`; team decision 2026-12-25, `lib/kitefin/db.rb:20-22`

### R-SEG-005 — Read secrets only from environment variables
- **Level:** MUST
- **Why:** the repository is public.
- **Verification:** review — no literal password, token or connection string with credentials in the diff.
- **Evidence:** team decision 2026-12-25, `lib/kitefin/db.rb:12-15`, `compose.yaml:7-8`

### R-SEG-006 — Parameterize every SQL value
- **Level:** MUST
- **Why:** inputs come from external sources.
- **Verification:** review — no string interpolation of values into SQL.
- **Evidence:** team decision 2026-12-25, `spec/db_spec.rb:16-20` (identifiers in DDL, not values)

## Observability

### R-OBS-001 — Quarantine and dead letters emit a structured error log and appear in a view
- **Level:** MUST
- **Why:** operators must notice pending failures.
- **Verification:** test — `bundle exec rspec spec/quarantine_spec.rb`, `publisher`, `views`
- **Evidence:** `docs/product/reliable-shipment-state.md § 5` (RNF-3)

## Tests

### R-TST-001 — Write tests in RSpec and lint with RuboCop
- **Level:** MUST
- **Why:** one test and style toolchain.
- **Verification:** `bundle exec rspec` and `bundle exec rubocop` (`docs/agents/validation.md`).
- **Evidence:** `docs/adr/0001-architecture.md § Decision`, `Gemfile:12-13`, `spec/db_spec.rb:7`, `.rubocop.yml:1-11`

### R-TST-002 — Inject clock and randomness into time or retry logic
- **Level:** MUST
- **Why:** retry and jitter must be testable deterministically.
- **Verification:** review — `Time.now`, `sleep` and `rand` are not called directly inside retry logic.
- **Evidence:** team decision 2026-12-25

### R-TST-003 — A spec that changes the schema creates and drops its own database
- **Level:** SHOULD
- **Why:** migrations are proven from an empty database, and the development data is not touched.
- **Verification:** review — a spec that runs migrations or DDL does so in a database it creates and drops.
- **Evidence:** `spec/db_spec.rb:10-22`; team decision 2026-12-25
