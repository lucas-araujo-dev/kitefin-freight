.PHONY: setup migrate test lint down

setup:
	bundle install
	docker compose up -d --wait
	$(MAKE) migrate

migrate:
	bundle exec ruby -Ilib -e 'require "kitefin/db"; Kitefin::DB.migrate(Kitefin::DB.connect)'

test:
	bundle exec rspec

lint:
	bundle exec rubocop

down:
	docker compose down
