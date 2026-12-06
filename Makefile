.PHONY: test lint

test:
	docker compose -f docker-compose.test.yml run --rm test

lint:
	docker compose -f docker-compose.test.yml run --rm test bash -c "shellcheck -x bin/acma install.sh lib/core/*.sh lib/modules/security/*.sh tests/run_tests.sh"
