---
title: Reliable shipment state
slug: reliable-shipment-state
status: ready
owner: —
created: 2026-12-25
updated: 2026-12-25
tracker_item: milestone-1
cards: ["#1", "#2", "#3", "#4", "#5", "#6", "#7", "#8", "#9", "#10", "#11", "#12", "#13", "#14", "#15", "#16", "#17"]
---

# Reliable shipment state (Kitefin Freight, Case 1)

## 1. Problem

Kitefin's ERP, CRM and nightly CSV export each describe the same shipments, and they disagree:
records arrive duplicated, late or out of order, and identifiers do not always match across
systems (fact: `README.md`, case statement).

This is a Forward Deployed Engineer portfolio case (fact: stakeholder, 2026-12-25). The company,
systems and data are simulated.

**Contract:** it works when the operations team and agents can query one reliable shipment state
across ERP, CRM and CSV without losing events, duplicating effects or applying updates out of order.

## 2. Audience

- **Users:** Kitefin operations team (queries state, handles review and failure queues); agents
  (read-only access).
- **Affected:** the ERP, which receives published changes.
- **Decision maker:** the repository owner, who is also the reader and maintainer of the case.

## 3. Scope

### In (first delivery)

- Raw storage of everything received, with full replay.
- Idempotent ingestion with version-based ordering and versioned soft delete.
- Quarantine with alert and replay.
- Consolidation of ERP, CRM and CSV with field ownership.
- Publication of changes and customer links back to a simulated ERP.
- Customer entity resolution with a human review queue.
- SQL views for operations and a read-only MCP server for agents.
- `make demo`, delivery simulator and operational runbook.

### Non-goals

- Web interface.
- Integration with a real ERP or CRM.
- Cloud deployment.
- Authentication.
- Multi-tenancy.

## 4. Functional requirements

<a id="rf-1"></a>
### RF-1 — Raw storage and replay

Every record received from any source is stored unmodified before processing, including invalid
and duplicated ones. Stored records are never changed or deleted. A full replay rebuilds the
shipment state from them, and publishes nothing to the ERP that was already published.

<a id="rf-2"></a>
### RF-2 — Idempotent ingestion

ERP and CRM events carry `event_id` and `version`. Delivering the same `event_id` again produces
no new effect.

<a id="rf-3"></a>
### RF-3 — Version-based ordering

Within a source, an event with a version older than the one already applied does not change the
state. Ordering never uses timestamps. Versions of different sources are not compared.

<a id="rf-4"></a>
### RF-4 — Versioned soft delete

A deletion or cancellation marks the record as deleted at its version and keeps it. An older event
arriving later does not bring it back.

<a id="rf-5"></a>
### RF-5 — Field ownership

- ERP owns shipment status, dates, amounts and cancellation.
- CRM owns customer name, contact and address.
- A source never overwrites a field owned by another source.

<a id="rf-6"></a>
### RF-6 — Nightly CSV

CSV rows have no `event_id` or `version`. A row's identity comes from its content, so resending it
has no new effect. CSV only fills gaps: it never overwrites a value from a versioned source. Among
CSV batches, the newer batch wins, so loading an old batch does not regress values.

<a id="rf-7"></a>
### RF-7 — Shipment identity

Only the ERP creates shipments. Records are joined only by exact normalized shipment key, never by
similarity. CRM or CSV records with no matching shipment stay pending, are visible in the review
queue, and are applied when the ERP shipment arrives.

<a id="rf-8"></a>
### RF-8 — Quarantine

A record with a broken schema (for example a renamed column) goes to quarantine with the reason,
without stopping the valid records. It raises an alert and can be replayed after the cause is fixed.

<a id="rf-9"></a>
### RF-9 — Publication to the ERP

Consolidated shipment changes originating outside the ERP, and customer links, are published to a
simulated ERP. A change and its pending publication are recorded atomically. Failed publications
are retried with exponential backoff and jitter; after 5 attempts they go to a dead-letter queue,
which raises an alert and can be reprocessed. Changes received from the ERP are not echoed back.

<a id="rf-10"></a>
### RF-10 — Customer entity resolution

CRM and ERP customers are linked by exact match, or by similarity only when a safe margin
separates the best candidate. Ambiguous cases go to a human review queue, where a person approves
or rejects the link through a command line that lists, approves and rejects pending items. A human
decision is kept across replays.

<a id="rf-11"></a>
### RF-11 — Query access

Operations query the consolidated state, the review queue, quarantine and dead letters through SQL
views. Agents query the consolidated state through a read-only MCP server.

<a id="rf-12"></a>
### RF-12 — Demo, simulator and runbook

`make demo` runs everything locally with PostgreSQL. The simulator produces 6,000 or more
deliveries including duplicates, out-of-order events and old loads, with synthetic ERP, CRM and CSV
data, and generates the deterministic expected state together with that data. A runbook covers quarantine, replay, dead letters and review.

## 5. Non-functional requirements

| ID | Type | Requirement | Origin |
| :--- | :--- | :--- | :--- |
| RNF-1 | Demo time | `make demo` finishes in under 5 minutes, locally | stakeholder, 2026-12-25 |
| RNF-2 | Volume | 6,000 or more deliveries in the simulation | stakeholder, 2026-12-25 |
| RNF-3 | Alerting | Quarantine and dead letters produce a structured error log and appear in a pending-items view | stakeholder, 2026-12-25 |

## 6. Success metrics

| KPI | Baseline | Target | How to measure |
| :--- | :--- | :--- | :--- |
| Lost events | none (no system yet) | 0 | every delivery is accounted for in raw storage as applied, duplicate, stale, pending or quarantined |
| Shipments with wrong status after full replay | none | 0 | reproducible script against the expected state generated by the simulator |
| False automatic customer links | none | 0 on the labelled dataset | reproducible matching script |
| Human review rate | none | measured and reported, no target yet | reproducible matching script |

## 7. Acceptance criteria

- **AC-1 (RF-1):** Given processed deliveries, when a full replay runs, then the shipment state is
  the same as before and nothing already published is published again.
- **AC-2 (RF-2):** Given an applied event, when the same `event_id` arrives again, then state and
  publications do not change.
- **AC-3 (RF-3):** Given version 3 applied, when version 2 of the same source arrives, then the
  state does not change.
- **AC-4 (RF-4):** Given a shipment deleted at version 5, when version 4 arrives, then it stays
  deleted.
- **AC-5 (RF-5):** Given a status from the ERP, when the CRM or CSV reports another status, then
  the ERP status remains.
- **AC-6 (RF-6):** Given a newer CSV batch loaded, when an older batch is loaded, then no value
  regresses; and when a row is resent, then nothing changes.
- **AC-7 (RF-7):** Given a CRM record for an unknown shipment key, when it arrives, then it is
  pending in the review queue; when the ERP creates that shipment, then it is applied.
- **AC-8 (RF-8):** Given a CSV with a renamed column, when it is loaded, then its records are
  quarantined with the reason and an alert; after the fix, replay applies them.
- **AC-9 (RF-9):** Given the simulated ERP failing, when 5 attempts fail, then the publication is
  in the dead-letter queue with an alert.
- **AC-10 (RF-9):** Given a change received from the ERP, when it is applied, then it is not
  published back.
- **AC-11 (RF-10):** Given two close candidates for a customer, when resolution runs, then no
  automatic link is made and the case is queued for review.
- **AC-12 (RF-11):** Given an MCP client, when it queries shipments, then it gets the consolidated
  state and has no way to change data.
- **AC-13 (RF-12):** Given a clean clone with PostgreSQL available, when `make demo` runs, then it
  finishes in under 5 minutes and reports the metrics of section 6.

## 9. Risks and constraints

### Risks

- The CSV has no version, so content identity cannot tell a legitimate return to an earlier value
  from a resent row.
- Exact shipment keys may leave many records pending if source identifiers differ widely.
- A zero-false-link target may produce a large review queue.

### Given technical constraints

| ID | Constraint | Origin |
| :--- | :--- | :--- |
| RT-1 | Ruby and PostgreSQL | stakeholder, 2026-12-25 |
| RT-2 | Immutable raw store | stakeholder, 2026-12-25 |
| RT-3 | Transactional outbox; exponential retry with jitter; DLQ after 5 attempts | stakeholder, 2026-12-25 |
| RT-4 | Runs locally through `make demo` | stakeholder, 2026-12-25 |

## 10. Open questions

| ID | Question | Blocking? | Who answers | Status |
| :--- | :--- | :--- | :--- | :--- |
| OQ-1 | Is the reference state for "wrong status" the expected result generated by the simulator? | no | stakeholder | resolved: yes, a deterministic expected state |
| OQ-2 | How does a person approve or reject a review item without a web interface? | no | stakeholder | resolved: command line |
| OQ-3 | Is there a target for the human review rate after the first measurement? | no | stakeholder | resolved: measure and report only; may be calibrated later |

## 11. Decisions

| Date | Decision | Who | Context |
| :--- | :--- | :--- | :--- |
| 2026-12-25 | Field ownership per source (RF-5) | stakeholder | interview |
| 2026-12-25 | Synthetic data; CSV without `event_id` or `version`, fills gaps only | stakeholder | interview |
| 2026-12-25 | Publish both shipment changes and customer links to a simulated ERP | stakeholder | interview |
| 2026-12-25 | SQL views and read-only MCP server in the first delivery | stakeholder | interview |
| 2026-12-25 | Zero false automatic links; review rate only measured | stakeholder | interview |
| 2026-12-25 | Only the ERP creates shipments; join by exact normalized key | stakeholder | interview |
| 2026-12-25 | Alerts by structured log and view | stakeholder | interview |
| 2026-12-25 | Non-goals accepted; no deadline | stakeholder | interview |
| 2026-12-25 | The simulator generates the deterministic expected state with the data (OQ-1) | stakeholder | follow-up |
| 2026-12-25 | Review items are listed, approved and rejected through a command line (OQ-2) | stakeholder | follow-up |
| 2026-12-25 | Review rate only measured for now; zero false links is the hard limit (OQ-3) | stakeholder | follow-up |

## 12. Card coverage

| Requirement | Cards |
| :--- | :--- |
| RF-1 | #2, #8 |
| RF-2, RF-3 | #3 |
| RF-4 | #4 |
| RF-5 | #6 |
| RF-6 | #7 |
| RF-7 | #3, #6 |
| RF-8 | #5 |
| RF-9 | #9, #10 |
| RF-10 | #11, #12 |
| RF-11 | #13, #14 |
| RF-12 | #1, #15, #16, #17 |
