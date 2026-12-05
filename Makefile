FLUTTER ?= $(shell command -v fvm >/dev/null 2>&1 && echo "fvm flutter" || echo "flutter")

.PHONY: install up-all up-dev up-infra run-simulator run-client-dev run-client-remote test test-ingestor test-broker-auth test-integration verify-mqtt lint benchmark-load benchmark-latency

install:
	uv sync --all-packages
	cd apps/client && $(FLUTTER) pub get

up-all:
	docker compose -f deployments/docker-compose.yml up -d

up-dev:
	docker compose -f deployments/docker-compose.yml -f deployments/docker-compose.dev.yml up -d

up-infra:
	docker compose -f deployments/docker-compose.yml up -d --no-build db broker nginx

run-client-dev:
	cd apps/client && $(FLUTTER) run --dart-define-from-file=config/dev.json

run-client-remote:
	cd apps/client && $(FLUTTER) run --dart-define-from-file=config/remote.json

run-simulator:
	cd apps/simulator && uv run python -m simulator.main

test:
	uv run pytest --cov=apps/ingestor --cov-report=term-missing --cov-fail-under=70
	cd apps/client && $(FLUTTER) test

test-ingestor:
	uv run pytest apps/ingestor/tests --cov=apps/ingestor --cov-report=term-missing --cov-fail-under=70

test-broker-auth:
	uv run pytest tests/test_broker_auth.py

test-integration:
	uv run pytest -m integration -v -s

verify-mqtt:
	uv run python -m simulator.verifier

lint:
	uv run ruff check .
	cd apps/client && $(FLUTTER) analyze

benchmark-load:
	uv run python -m simulator.benchmark --clear

benchmark-latency:
	uv run python apps/gateway/scripts/measure_latency.py
