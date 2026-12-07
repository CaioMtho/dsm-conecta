FLUTTER ?= $(shell command -v fvm >/dev/null 2>&1 && echo "fvm flutter" || echo "flutter")

.PHONY: install up-all up-dev up-infra seed-dev seed-content export-open-data run-simulator run-client-dev run-client-web run-client-remote build-client-apk build-client-web build-client-linux test test-ingestor test-broker-auth test-integration verify-mqtt lint benchmark-load benchmark-latency load-test-scale

install:
	uv sync --all-packages
	cd apps/client && fvm install && $(FLUTTER) pub get

up-all:
	docker compose -f deployments/docker-compose.yml up -d

up-dev:
	docker compose -f deployments/docker-compose.yml -f deployments/docker-compose.dev.yml up -d

up-infra:
	docker compose -f deployments/docker-compose.yml up -d --no-build db broker nginx

seed-dev:
	docker compose -f deployments/docker-compose.yml exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$${POSTGRES_USER:-dsm_user}" -d "$${POSTGRES_DB:-dsm_conecta}"' < deployments/docker/seed-dev.sql

seed-content:
	docker compose -f deployments/docker-compose.yml exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$${POSTGRES_USER:-dsm_user}" -d "$${POSTGRES_DB:-dsm_conecta}"' < deployments/docker/seed-content.sql

export-open-data:
	uv run python scripts/export_open_data.py --base-url "$${OPEN_DATA_BASE_URL:-http://localhost}" --output-dir docs/open-data/datasets

run-client-dev:
	cd apps/client && $(FLUTTER) run --dart-define-from-file=config/dev.json

run-client-web:
	cd apps/client && $(FLUTTER) run -d chrome --web-port=8080 --dart-define-from-file=config/dev.json

run-client-remote:
	cd apps/client && $(FLUTTER) run --dart-define-from-file=config/remote.json

build-client-apk:
	cd apps/client && $(FLUTTER) build apk --release --dart-define-from-file=config/dev.json

build-client-web:
	cd apps/client && $(FLUTTER) build web --release --dart-define-from-file=config/dev.json
	mkdir -p deployments/docker/web
	find deployments/docker/web -mindepth 1 ! -name '.gitkeep' -delete
	cp -R apps/client/build/web/. deployments/docker/web/

build-client-linux:
	cd apps/client && $(FLUTTER) build linux --release --dart-define-from-file=config/dev.json

run-simulator:
	cd apps/simulator && uv run python -m simulator.main

test:
	uv run pytest -m "not integration" --cov=apps/ingestor --cov-report=term-missing --cov-fail-under=70
	uv run pytest -m "not integration" --cov=apps/gateway/src --cov-report=term-missing --cov-fail-under=70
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

load-test-scale:
	uv run python -m simulator.load_test
