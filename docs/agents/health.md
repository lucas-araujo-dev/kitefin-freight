---
provider: none
secret_env: []
window_minutes: 30
baseline_offset: 7d
ingest_delay_minutes: 3
settle_minutes: 10
watch_minutes: 30
interval_minutes: 5
breach_cards: propose
---

# Production health

Read by `watch-health`. With `provider: none` the skill answers `UNKNOWN`.

## Operations

| Operation | Via | How |
| :--- | :--- | :--- |
| `health.query` | manual | No provider configured |
| `health.deploys` | manual | No deploys yet |

## Services

| Service | Provider name | Environment | Owner |
| :--- | :--- | :--- | :--- |

## Indicators

None. Limits are a team decision.

## SLOs

None.
