---
source: planned by the team at setup; no CI or Gemfile yet
setup: 'bundle install'
format: ''
lint: 'bundle exec rubocop'
typecheck: ''
test: 'bundle exec rspec'
test_focused: 'bundle exec rspec {path}'
integration: ''
build: ''
security: ''
services: ''
order: [format, lint, typecheck, test, integration, build]
baseline:
  measured_at: 2026-12-25
  status: partial
  durations_s: {}
---

# Validation

## Notes

- Baseline **not measured**: the repository has no code, `Gemfile` or specs. `partial` here does
  not mean something is broken.
- The first card must add `Gemfile`, RSpec and RuboCop, then re-measure the baseline.
- TODO confirm: commands against the real project.
- `format`, `typecheck`, `integration`, `build` and `security` do not exist yet.
- `services` is empty until a PostgreSQL setup (for example a Compose file) is committed.

## Known flaky tests

None known.
