from __future__ import annotations

import csv
import io
import json
from datetime import UTC, datetime, timedelta
from typing import Any

import pytest
from gateway.config import GatewaySettings
from gateway.dependencies import get_auth_service
from gateway.main import create_app
from gateway.repositories.metrics_repo import HistoricalMetricRow
from gateway.routers.metrics import get_metrics_service
from gateway.services.auth_service import AuthService
from gateway.services.metrics_service import CSV_EXPORT_HEADERS, MetricsService
from httpx import ASGITransport, AsyncClient

FORBIDDEN_PII_FIELDS = frozenset(
    {
        "session_id",
        "event_id",
        "ip",
        "ip_address",
        "email",
        "user_id",
        "visitor_id",
        "client_id",
        "mac",
        "cpf",
        "phone",
        "name",
    }
)


class _FakePublicMetricsRepo:
    def __init__(self, rows: list[HistoricalMetricRow] | None = None) -> None:
        self.rows = list(rows or [])
        self.calls: list[dict[str, Any]] = []

    async def query_historical_metrics(
        self,
        *,
        granularity: str,
        from_dt: datetime,
        to_dt: datetime,
        category: str | None = None,
        source: str | None = None,
    ) -> list[HistoricalMetricRow]:
        return []

    async def query_aggregated_metrics(
        self,
        *,
        granularity: str,
        from_dt: datetime,
        to_dt: datetime,
        min_group_size: int | None = None,
    ) -> list[HistoricalMetricRow]:
        self.calls.append(
            {
                "granularity": granularity,
                "from_dt": from_dt,
                "to_dt": to_dt,
                "min_group_size": min_group_size,
            }
        )
        return [
            r
            for r in self.rows
            if from_dt <= r.bucket <= to_dt
            and (min_group_size is None or r.event_count >= min_group_size)
        ]


def _sample_rows(now: datetime) -> list[HistoricalMetricRow]:
    b1 = (now - timedelta(hours=3)).replace(minute=0, second=0, microsecond=0)
    b2 = (now - timedelta(hours=2)).replace(minute=0, second=0, microsecond=0)
    b3 = (now - timedelta(hours=1)).replace(minute=0, second=0, microsecond=0)
    return [
        HistoricalMetricRow(
            bucket=b1,
            category="interacao_tela",
            source="app_mobile",
            screen_name="/projects",
            event_ref_id="",
            quiz_profile="",
            event_count=25,
            visitor_count_sum=0,
            avg_duration_seconds=4.5,
        ),
        HistoricalMetricRow(
            bucket=b2,
            category="questionario_vocacional",
            source="app_web",
            screen_name="",
            event_ref_id="",
            quiz_profile="backend_dados",
            event_count=9,
            visitor_count_sum=0,
            avg_duration_seconds=None,
        ),
        HistoricalMetricRow(
            bucket=b2,
            category="questionario_vocacional",
            source="app_web",
            screen_name="",
            event_ref_id="",
            quiz_profile="fullstack",
            event_count=10,
            visitor_count_sum=0,
            avg_duration_seconds=12.0,
        ),
        HistoricalMetricRow(
            bucket=b3,
            category="contagem_estande",
            source="sensor_simulator",
            screen_name="",
            event_ref_id="",
            quiz_profile="",
            event_count=12,
            visitor_count_sum=38,
            avg_duration_seconds=None,
        ),
        HistoricalMetricRow(
            bucket=b3,
            category="presenca_evento",
            source="app_mobile",
            screen_name="",
            event_ref_id="550e8400-e29b-41d4-a716-446655440010",
            quiz_profile="",
            event_count=4,
            visitor_count_sum=0,
            avg_duration_seconds=None,
        ),
    ]


def _collect_json_keys(node: Any) -> set[str]:
    keys: set[str] = set()
    if isinstance(node, dict):
        for k, v in node.items():
            keys.add(str(k))
            keys.update(_collect_json_keys(v))
    elif isinstance(node, list):
        for item in node:
            keys.update(_collect_json_keys(item))
    return keys


async def test_public_export_requires_no_auth_and_works_when_https_admin_enabled(
    seeded_app,
    users_repo,
    fake_pool,
):
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    repo = _FakePublicMetricsRepo(_sample_rows(now))
    seeded_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=repo, clock=lambda: now
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        for fmt in ("csv", "json"):
            resp = await ac.get("/api/v1/metrics/public/export", params={"format": fmt})
            assert resp.status_code == 200

    https_settings = GatewaySettings(
        jwt_secret="https-test-secret-key-with-more-than-32-bytes",
        admin_initial_password="HardenedPassword@2026",
        require_https_admin=True,
    )
    https_auth_service = AuthService(users_repo=users_repo, settings=https_settings)
    https_app = create_app(settings=https_settings, init_db=False)
    https_app.state.db_pool = fake_pool
    https_app.dependency_overrides[get_auth_service] = lambda: https_auth_service
    https_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=repo, clock=lambda: now
    )

    async with AsyncClient(
        transport=ASGITransport(app=https_app, raise_app_exceptions=False),
        base_url="http://testserver",
    ) as ac:
        for fmt in ("csv", "json"):
            resp = await ac.get("/api/v1/metrics/public/export", params={"format": fmt})
            assert resp.status_code == 200


async def test_public_export_always_enforces_rn08_even_if_public_only_false_is_passed(
    seeded_app,
):
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    repo = _FakePublicMetricsRepo(_sample_rows(now))
    seeded_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=repo, clock=lambda: now
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        csv_resp = await ac.get(
            "/api/v1/metrics/public/export",
            params={"format": "csv", "public_only": "false"},
        )
        assert csv_resp.status_code == 200
        assert repo.calls[-1]["min_group_size"] == 10

        csv_rows = list(csv.DictReader(io.StringIO(csv_resp.text)))
        assert len(csv_rows) == 3
        assert all(int(row["event_count"]) >= 10 for row in csv_rows)

        json_resp = await ac.get(
            "/api/v1/metrics/public/export",
            params={"format": "json", "public_only": "false"},
        )
        assert json_resp.status_code == 200
        assert repo.calls[-1]["min_group_size"] == 10

        payload = json.loads(json_resp.text)
        assert payload["public_only"] is True
        assert payload["privacy_policy"] == {"min_group_size": 10, "anonymized": True}
        assert len(payload["items"]) == 3
        assert all(item["event_count"] >= 10 for item in payload["items"])


async def test_public_export_privacy_audit_has_no_individual_identifiers(seeded_app):
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    repo = _FakePublicMetricsRepo(_sample_rows(now))
    seeded_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=repo, clock=lambda: now
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        csv_resp = await ac.get(
            "/api/v1/metrics/public/export", params={"format": "csv"}
        )
        assert csv_resp.status_code == 200
        reader = csv.DictReader(io.StringIO(csv_resp.text))
        assert reader.fieldnames is not None
        assert tuple(reader.fieldnames) == CSV_EXPORT_HEADERS
        assert FORBIDDEN_PII_FIELDS.isdisjoint(set(reader.fieldnames))
        for field in ("session_id", "event_id", "ip", "email"):
            assert field not in csv_resp.text.lower()

        json_resp = await ac.get(
            "/api/v1/metrics/public/export", params={"format": "json"}
        )
        assert json_resp.status_code == 200
        payload = json.loads(json_resp.text)
        all_keys = _collect_json_keys(payload)
        assert FORBIDDEN_PII_FIELDS.isdisjoint(all_keys)
        for field in ("session_id", "event_id", "ip", "email"):
            assert field not in all_keys


@pytest.mark.parametrize(
    ("fmt", "granularity", "expected_media_type"),
    [
        ("csv", "day", "text/csv; charset=utf-8"),
        ("csv", "hour", "text/csv; charset=utf-8"),
        ("json", "day", "application/json; charset=utf-8"),
        ("json", "hour", "application/json; charset=utf-8"),
    ],
)
async def test_public_export_headers_and_valid_payload_parsing(
    seeded_app,
    fmt: str,
    granularity: str,
    expected_media_type: str,
):
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    repo = _FakePublicMetricsRepo(_sample_rows(now))
    seeded_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=repo, clock=lambda: now
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        resp = await ac.get(
            "/api/v1/metrics/public/export",
            params={"format": fmt, "granularity": granularity},
        )
        assert resp.status_code == 200
        assert resp.headers["content-type"].startswith(expected_media_type)
        assert (
            resp.headers["content-disposition"]
            == f'attachment; filename="dsm-conecta-dados-abertos-{granularity}.{fmt}"'
        )

        if fmt == "csv":
            rows = list(csv.DictReader(io.StringIO(resp.text)))
            assert len(rows) == 3
            assert rows[0]["category"] == "interacao_tela"
        else:
            payload = json.loads(resp.text)
            assert payload["granularity"] == granularity
            assert len(payload["items"]) == 3


async def test_public_export_validates_format_and_date_ranges_422(seeded_app):
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    seeded_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=_FakePublicMetricsRepo([]), clock=lambda: now
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        missing_fmt = await ac.get("/api/v1/metrics/public/export")
        assert missing_fmt.status_code == 422
        assert missing_fmt.json()["error"]["code"] == "validation_error"

        invalid_fmt = await ac.get(
            "/api/v1/metrics/public/export", params={"format": "xml"}
        )
        assert invalid_fmt.status_code == 422
        assert invalid_fmt.json()["error"]["code"] == "validation_error"

        invalid_granularity = await ac.get(
            "/api/v1/metrics/public/export",
            params={"format": "csv", "granularity": "week"},
        )
        assert invalid_granularity.status_code == 422

        for fmt in ("csv", "json"):
            bad_order = await ac.get(
                "/api/v1/metrics/public/export",
                params={
                    "format": fmt,
                    "from": now.isoformat(),
                    "to": now.isoformat(),
                },
            )
            assert bad_order.status_code == 422
            assert bad_order.json()["error"]["code"] == "validation_error"

            too_wide_hour = await ac.get(
                "/api/v1/metrics/public/export",
                params={
                    "format": fmt,
                    "granularity": "hour",
                    "from": (now - timedelta(days=91)).isoformat(),
                    "to": now.isoformat(),
                },
            )
            assert too_wide_hour.status_code == 422
            assert too_wide_hour.json()["error"]["code"] == "validation_error"

            too_wide_day = await ac.get(
                "/api/v1/metrics/public/export",
                params={
                    "format": fmt,
                    "granularity": "day",
                    "from": (now - timedelta(days=365 * 5 + 1)).isoformat(),
                    "to": now.isoformat(),
                },
            )
            assert too_wide_day.status_code == 422
            assert too_wide_day.json()["error"]["code"] == "validation_error"


async def test_public_export_openapi_contract(client: AsyncClient):
    resp = await client.get("/openapi.json")
    assert resp.status_code == 200
    spec = resp.json()
    path_item = spec["paths"]["/api/v1/metrics/public/export"]
    op = path_item["get"]

    assert op["tags"] == ["Metrics"]
    assert "security" not in op
    assert op.get("summary")
    description = op.get("description", "")
    for ref in ("RNF03", "RN08", "RNF16"):
        assert ref in description

    responses = op["responses"]
    assert "200" in responses
    assert "422" in responses
    content_200 = responses["200"]["content"]
    assert "text/csv" in content_200
    assert "application/json" in content_200

    params_by_name = {p["name"]: p for p in op["parameters"]}
    assert set(params_by_name) == {"format", "granularity", "from", "to"}
    assert params_by_name["format"]["required"] is True
    assert "public_only" not in params_by_name
