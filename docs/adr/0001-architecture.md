# 0001. Architecture of the shipment state pipeline

- Status: accepted
- Date: 2026-12-25
- PRD: [reliable-shipment-state](../product/reliable-shipment-state.md)

## Context

Given constraints (PRD section 9): Ruby and PostgreSQL (RT-1), immutable raw store (RT-2),
transactional outbox with exponential retry, jitter and DLQ after 5 attempts (RT-3), local run
through `make demo` (RT-4).

## Decision

- Plain Ruby, no web framework, with Sequel and `pg`. RSpec and RuboCop. PostgreSQL through Docker
  Compose.
- One database transaction per delivery, with a lock per shipment key.
- Replay rebuilds derived tables in arrival order. It keeps raw deliveries, human decisions and the
  outbox.
- Publication idempotency key: origin raw delivery plus entity.
- CSV batch order comes from a sequence number in the file name (`shipments_000042.csv`).
- Similarity uses `pg_trgm`; threshold and margin are calibrated on the labelled dataset.
- The simulated ERP is a local HTTP process.
- The MCP server uses the `mcp` gem and a read-only database role.

## Alternatives

- Rails: more structure than a pipeline without a web interface needs.
- External message broker: PostgreSQL already provides the outbox and `SKIP LOCKED`.
- Ordering by timestamp: rejected by the PRD (RF-3).

## Consequences

- The project owns its migration runner and test setup.
- Replay cost grows linearly with the raw store.
- Docker is required to run the demo.
