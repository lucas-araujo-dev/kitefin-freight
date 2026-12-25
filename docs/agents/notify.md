---
channel: manual
target: Engineer
secret_env: —
events: [parked, pr_opened, pr_merged, attack_survived, ci_broken_base, health_breach]
mention_on: [parked, attack_survived, health_breach]
---

# Notifications

## Operations

| Operation | Via | How |
| :--- | :--- | :--- |
| `notify.send` | manual | Write the notice in the conversation, or return it to the calling orchestrator |
| `notify.send` (fallback) | cli | Comment on the card (`tracker.comment`) or PR (`host.pr.comment`) |

## `manual` channel

- Write the message ready to read, in the format below, without being asked.
- `mention_on` events also go to the fallback, since the conversation may not be read in time.
- In a non-interactive session with no orchestrator, use only the fallback. An undelivered notice
  is **not** a B7 block: record it in the final summary and continue.

## Format

One title line, up to 3 context lines and one link, in English.
