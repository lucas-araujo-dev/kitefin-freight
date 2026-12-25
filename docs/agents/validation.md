---
source: measured on the scaffold (card #1); no CI yet
setup: 'bundle install'
format: ''
lint: 'bundle exec rubocop'
typecheck: ''
test: 'bundle exec rspec'
test_focused: 'bundle exec rspec {path}'
integration: ''
build: ''
security: ''
services: 'docker compose up -d --wait'
order: [format, lint, typecheck, test, integration, build]
baseline:
  measured_at: 2026-12-25
  status: green
  durations_s: {lint: 3, test: 1}
---

# Validation

## Notes

- Run `services` before `test`: the specs need the PostgreSQL from `compose.yaml`, on
  `127.0.0.1:5433`. `DATABASE_URL` overrides the address.
- `make setup` installs gems, starts PostgreSQL and applies the migrations.
- `format`, `typecheck`, `integration`, `build` and `security` do not exist yet.

## Known flaky tests

None known.
