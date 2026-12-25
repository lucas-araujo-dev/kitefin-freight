# Kitefin Freight

**Case 1 — Three systems, three versions of the truth** · Ruby + Postgres

> This works when Kitefin's operations team and agents can read one reliable shipment state across ERP, CRM, and nightly CSV exports without losing, duplicating, or applying events out of order.

## The problem

Kitefin's ERP, CRM, and nightly CSV exports each describe the same shipments, and they disagree: records arrive duplicated, late, or out of order, and identifiers don't always match across systems.

## Goal

A replayable, idempotent ingestion pipeline that turns those three sources into one reliable shipment state:

- raw event storage, so any run can be replayed;
- idempotency by `event_id` and version-based ordering for out-of-order events;
- outbox pattern for downstream updates;
- quarantine queue for records that fail validation;
- entity resolution across ERP, CRM, and CSV, with human review for uncertain matches.

Target metric: **0 lost events, 0 duplicate effects**.

## Stack

- Ruby
- PostgreSQL

## Development workflow

This repository uses [Dédalo](https://github.com/lucas-araujo-dev/dedalo) skills (`setup-project`, `shape-product`, `plan-cards`, `write-rules`, `run-card`, `attack-local`, `watch-pr`).

## Demo

```bash
make demo
```

_(coming soon)_
