---
logs: none
metrics: none
traces: none
errors: none
dashboards: none
---

# Observability

Instrumentation is part of the change, not a later step. How signals are read in production is in
`health.md`.

## Conventions

None detected yet: there is no code.

## What to instrument in a change

- New entry point (endpoint, job, consumer, command): entry and exit log with outcome, count and
  error metrics, a span if it calls an external dependency.
- New error path: error-level log with enough context to act, without personal data or secrets.
- Business rule that affects a PRD KPI: a metric that allows measuring it.

## Never log

Passwords, tokens, personal documents, card data, full e-mail addresses and anything marked
sensitive in module rules.
