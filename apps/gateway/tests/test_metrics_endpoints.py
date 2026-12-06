from __future__ import annotations

import csv
import io
import json
from datetime import UTC, datetime, timedelta
from uuid import uuid4

from gateway.config import GatewaySettings
from gateway.dependencies import get_auth_service
from gateway.main import create_app
from gateway.repositories.metrics_repo import (
    DEFAULT_MAX_METRIC_ROWS,
    HistoricalMetricRow,
    MetricsRepository,
)
from gateway.routers.metrics import get_metrics_service
from gateway.schemas.auth import AdminUserCreate
from gateway.services.auth_service import AuthService
from gateway.services.metrics_service import MetricsService, _sanitize_csv_cell
from httpx import ASGITransport, AsyncClient
from schemas import EventCategory, EventSource, TelemetryEvent


class FakeMetricsRepo:
    def __init__(self, rows: list[HistoricalMetricRow] | None = None) -> None:
        self.rows = list(rows or [])
        self.calls: list[dict] = []

    async def query_historical_metrics(
        self,
        *,
        granularity: str,
        from_dt: datetime,
        to_dt: datetime,
        category: str | None = None,
        source: str | None = None,
    ) -> list[HistoricalMetricRow]:
        self.calls.append(
            {
                "method": "historical",
                "granularity": granularity,
                "from_dt": from_dt,
                "to_dt": to_dt,
                "category": category,
                "source": source,
            }
        )
        return [
            r
            for r in self.rows
            if from_dt <= r.bucket <= to_dt
            and (category is None or r.category == category)
            and (source is None or r.source == source)
        ]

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
                "method": "aggregated",
                "granularity": granularity,
                "from_dt": from_dt,
                "to_dt": to_dt,
                "min_group_size": min_group_size,
            }
        )
        grouped: dict[tuple, list[HistoricalMetricRow]] = {}
        for r in self.rows:
            if not (from_dt <= r.bucket <= to_dt):
                continue
            key = (
                r.bucket,
                r.category,
                r.source,
                r.screen_name,
                r.event_ref_id,
                r.quiz_profile,
            )
            grouped.setdefault(key, []).append(r)

        result: list[HistoricalMetricRow] = []
        for key, items in sorted(grouped.items()):
            total_events = sum(i.event_count for i in items)
            if min_group_size is not None and total_events < min_group_size:
                continue
            total_visitors = sum(i.visitor_count_sum for i in items)
            durations = [
                (i.avg_duration_seconds, i.event_count)
                for i in items
                if i.avg_duration_seconds is not None
            ]
            avg_dur = (
                sum(d * c for d, c in durations) / sum(c for _, c in durations)
                if durations
                else None
            )
            result.append(
                HistoricalMetricRow(
                    bucket=key[0],
                    category=key[1],
                    source=key[2],
                    screen_name=key[3],
                    event_ref_id=key[4],
                    quiz_profile=key[5],
                    event_count=total_events,
                    visitor_count_sum=total_visitors,
                    avg_duration_seconds=avg_dur,
                )
            )
        return result


class CapturingPool:
    def __init__(self) -> None:
        self.queries: list[tuple[str, tuple]] = []

    async def fetch(self, query: str, *args):
        self.queries.append((query, args))
        return []


async def _login_headers(client: AsyncClient, email: str, password: str) -> dict[str, str]:
    resp = await client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": password},
    )
    assert resp.status_code == 200, resp.text
    return {"Authorization": f"Bearer {resp.json()['access_token']}"}


def _sample_rows(now: datetime) -> list[HistoricalMetricRow]:
    bucket_1 = (now - timedelta(hours=2)).replace(minute=0, second=0, microsecond=0)
    bucket_2 = (now - timedelta(hours=1)).replace(minute=0, second=0, microsecond=0)
    return [
        HistoricalMetricRow(
            bucket=bucket_1,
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
            bucket=bucket_2,
            category="questionario_vocacional",
            source="app_web",
            screen_name="",
            event_ref_id="",
            quiz_profile="backend_dados",
            event_count=7,
            visitor_count_sum=0,
            avg_duration_seconds=None,
        ),
        HistoricalMetricRow(
            bucket=bucket_2,
            category="contagem_estande",
            source="sensor_simulator",
            screen_name="",
            event_ref_id="",
            quiz_profile="",
            event_count=12,
            visitor_count_sum=38,
            avg_duration_seconds=None,
        ),
    ]


async def test_admin_metrics_endpoints_require_auth_and_allow_editor_and_coordenador(
    seeded_app,
    test_settings: GatewaySettings,
    auth_service: AuthService,
):
    now = datetime.now(UTC)
    repo = FakeMetricsRepo(_sample_rows(now))
    seeded_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=repo, clock=lambda: now
    )

    await auth_service.create_user(
        AdminUserCreate(
            email="editor@fatec.sp.gov.br",
            name="Editor",
            password="Password@123",
            role="editor",
        )
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        for path in (
            "/api/v1/admin/metrics/realtime",
            "/api/v1/admin/metrics/historical",
            "/api/v1/admin/metrics/export?format=json",
        ):
            unauth = await ac.get(path)
            assert unauth.status_code == 401
            assert unauth.json()["error"]["code"] == "token_missing"

        coord_headers = await _login_headers(
            ac,
            test_settings.admin_initial_email,
            test_settings.admin_initial_password.get_secret_value(),
        )
        editor_headers = await _login_headers(
            ac, "editor@fatec.sp.gov.br", "Password@123"
        )

        for headers in (coord_headers, editor_headers):
            assert (
                await ac.get("/api/v1/admin/metrics/realtime", headers=headers)
            ).status_code == 200
            assert (
                await ac.get("/api/v1/admin/metrics/historical", headers=headers)
            ).status_code == 200
            assert (
                await ac.get(
                    "/api/v1/admin/metrics/export?format=json", headers=headers
                )
            ).status_code == 200


async def test_realtime_metrics_endpoint_returns_engine_snapshot_and_validates_params(
    seeded_app,
    test_settings: GatewaySettings,
):
    now = datetime.now(UTC)
    engine = seeded_app.state.analytics_engine
    engine._clock = lambda: now
    engine.ingest(
        TelemetryEvent(
            schema_version="1.0",
            timestamp=now,
            event_id=str(uuid4()),
            session_id=str(uuid4()),
            source=EventSource.APP_MOBILE,
            category=EventCategory.INTERACAO_TELA,
            payload={"screen_name": "/projects"},
        )
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        headers = await _login_headers(
            ac,
            test_settings.admin_initial_email,
            test_settings.admin_initial_password.get_secret_value(),
        )

        resp = await ac.get(
            "/api/v1/admin/metrics/realtime?window=15m&top_limit=5",
            headers=headers,
        )
        assert resp.status_code == 200
        body = resp.json()
        assert body["window"] == "15m"
        assert body["active_visitors"] == 1
        assert body["total_events"] == 1
        assert body["top_contents"] == [{"screen_name": "/projects", "access_count": 1}]
        assert "anomaly_status" in body
        assert "recent_alerts" in body

        bad_window = await ac.get(
            "/api/v1/admin/metrics/realtime?window=99m", headers=headers
        )
        assert bad_window.status_code == 422
        assert bad_window.json()["error"]["code"] == "validation_error"

        bad_limit = await ac.get(
            "/api/v1/admin/metrics/realtime?top_limit=100", headers=headers
        )
        assert bad_limit.status_code == 422


async def test_historical_metrics_validates_ranges_filters_and_defaults(
    seeded_app,
    test_settings: GatewaySettings,
):
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    repo = FakeMetricsRepo(_sample_rows(now))
    seeded_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=repo, clock=lambda: now
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        headers = await _login_headers(
            ac,
            test_settings.admin_initial_email,
            test_settings.admin_initial_password.get_secret_value(),
        )

        # Default hour -> 24h
        resp_hour = await ac.get("/api/v1/admin/metrics/historical", headers=headers)
        assert resp_hour.status_code == 200
        data_hour = resp_hour.json()
        assert data_hour["granularity"] == "hour"
        assert len(data_hour["items"]) == 3
        assert repo.calls[-1]["from_dt"] == now - timedelta(hours=24)
        assert repo.calls[-1]["to_dt"] == now

        # Default day -> 30d + filtro category/source
        resp_day = await ac.get(
            "/api/v1/admin/metrics/historical",
            params={
                "granularity": "day",
                "category": "interacao_tela",
                "source": "app_mobile",
            },
            headers=headers,
        )
        assert resp_day.status_code == 200
        data_day = resp_day.json()
        assert data_day["granularity"] == "day"
        assert len(data_day["items"]) == 1
        assert data_day["items"][0]["screen_name"] == "/projects"
        assert repo.calls[-1]["from_dt"] == now - timedelta(days=30)

        # from >= to -> 422
        bad_order = await ac.get(
            "/api/v1/admin/metrics/historical",
            params={"from": now.isoformat(), "to": now.isoformat()},
            headers=headers,
        )
        assert bad_order.status_code == 422
        assert bad_order.json()["error"]["code"] == "validation_error"

        # > 90 dias para hour -> 422
        too_wide_hour = await ac.get(
            "/api/v1/admin/metrics/historical",
            params={
                "granularity": "hour",
                "from": (now - timedelta(days=91)).isoformat(),
                "to": now.isoformat(),
            },
            headers=headers,
        )
        assert too_wide_hour.status_code == 422

        # > 5 anos para day -> 422
        too_wide_day = await ac.get(
            "/api/v1/admin/metrics/historical",
            params={
                "granularity": "day",
                "from": (now - timedelta(days=365 * 5 + 1)).isoformat(),
                "to": now.isoformat(),
            },
            headers=headers,
        )
        assert too_wide_day.status_code == 422


async def test_public_metrics_is_unauthenticated_and_suppresses_below_10(
    seeded_app,
    users_repo,
    fake_pool,
):
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    repo = FakeMetricsRepo(_sample_rows(now))
    seeded_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=repo, clock=lambda: now
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        resp = await ac.get("/api/v1/metrics/public")
        assert resp.status_code == 200
        body = resp.json()
        assert body["granularity"] == "day"
        assert body["privacy_policy"] == {"min_group_size": 10, "anonymized": True}
        # Apenas os 2 grupos >= 10 (25 e 12) permanecem; o grupo com 7 é suprimido
        assert len(body["items"]) == 2
        assert all(item["event_count"] >= 10 for item in body["items"])
        assert repo.calls[-1]["min_group_size"] == 10

    # Mesmo com require_https_admin=True, /api/v1/metrics/public segue público via HTTP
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
        pub_resp = await ac.get("/api/v1/metrics/public")
        assert pub_resp.status_code == 200


async def test_export_metrics_csv_and_json_and_public_only(
    seeded_app,
    test_settings: GatewaySettings,
):
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    repo = FakeMetricsRepo(_sample_rows(now))
    seeded_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=repo, clock=lambda: now
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        headers = await _login_headers(
            ac,
            test_settings.admin_initial_email,
            test_settings.admin_initial_password.get_secret_value(),
        )

        # format é obrigatório
        missing_fmt = await ac.get("/api/v1/admin/metrics/export", headers=headers)
        assert missing_fmt.status_code == 422

        # CSV completo (public_only=false)
        csv_resp = await ac.get(
            "/api/v1/admin/metrics/export",
            params={"format": "csv", "granularity": "day"},
            headers=headers,
        )
        assert csv_resp.status_code == 200
        assert csv_resp.headers["content-type"].startswith("text/csv; charset=utf-8")
        assert (
            csv_resp.headers["content-disposition"]
            == 'attachment; filename="dsm-conecta-metrics-day.csv"'
        )
        rows = list(csv.reader(io.StringIO(csv_resp.text)))
        assert rows[0] == [
            "bucket",
            "category",
            "source",
            "screen_name",
            "event_ref_id",
            "quiz_profile",
            "event_count",
            "visitor_count_sum",
            "avg_duration_seconds",
        ]
        assert len(rows) == 4  # cabeçalho + 3 linhas

        # CSV public_only=true -> filtra < 10
        csv_pub = await ac.get(
            "/api/v1/admin/metrics/export",
            params={"format": "csv", "granularity": "hour", "public_only": "true"},
            headers=headers,
        )
        assert csv_pub.status_code == 200
        assert (
            csv_pub.headers["content-disposition"]
            == 'attachment; filename="dsm-conecta-metrics-hour.csv"'
        )
        pub_rows = list(csv.reader(io.StringIO(csv_pub.text)))
        assert len(pub_rows) == 3  # cabeçalho + 2 linhas >= 10

        # JSON export
        json_resp = await ac.get(
            "/api/v1/admin/metrics/export",
            params={"format": "json", "granularity": "hour", "public_only": "true"},
            headers=headers,
        )
        assert json_resp.status_code == 200
        assert json_resp.headers["content-type"].startswith(
            "application/json; charset=utf-8"
        )
        assert (
            json_resp.headers["content-disposition"]
            == 'attachment; filename="dsm-conecta-metrics-hour.json"'
        )
        payload = json.loads(json_resp.text)
        assert payload["granularity"] == "hour"
        assert payload["public_only"] is True
        assert payload["privacy_policy"] == {"min_group_size": 10, "anonymized": True}
        assert len(payload["items"]) == 2


async def test_metrics_repository_queries_continuous_aggregates_and_having_clause():
    pool = CapturingPool()
    repo = MetricsRepository(pool)  # type: ignore[arg-type]
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    start = now - timedelta(hours=24)

    await repo.query_historical_metrics(
        granularity="hour",
        from_dt=start,
        to_dt=now,
        category="interacao_tela",
        source="app_mobile",
    )
    sql_hour, _ = pool.queries[-1]
    assert "FROM telemetry_hourly" in sql_hour
    assert "telemetry_events" not in sql_hour

    await repo.query_historical_metrics(
        granularity="day",
        from_dt=now - timedelta(days=7),
        to_dt=now,
    )
    sql_day, _ = pool.queries[-1]
    assert "FROM telemetry_daily" in sql_day
    assert "telemetry_events" not in sql_day

    await repo.query_aggregated_metrics(
        granularity="day",
        from_dt=now - timedelta(days=7),
        to_dt=now,
        min_group_size=10,
    )
    sql_pub, _ = pool.queries[-1]
    assert "FROM telemetry_daily" in sql_pub
    assert "GROUP BY bucket, category, source, screen_name, event_ref_id, quiz_profile" in sql_pub
    assert "HAVING SUM(event_count) >= 10" in sql_pub

    await repo.query_aggregated_metrics(
        granularity="hour",
        from_dt=start,
        to_dt=now,
        min_group_size=None,
    )
    sql_export_all, _ = pool.queries[-1]
    assert "FROM telemetry_hourly" in sql_export_all
    assert "HAVING SUM(event_count) >= 10" not in sql_export_all


async def test_metrics_openapi_contract(client: AsyncClient):
    resp = await client.get("/openapi.json")
    assert resp.status_code == 200
    spec = resp.json()
    paths = spec["paths"]

    for admin_path in (
        "/api/v1/admin/metrics/realtime",
        "/api/v1/admin/metrics/historical",
        "/api/v1/admin/metrics/export",
    ):
        op = paths[admin_path]["get"]
        assert op["tags"] == ["Metrics"]
        assert {"HTTPBearer": []} in op["security"]

    pub_op = paths["/api/v1/metrics/public"]["get"]
    assert pub_op["tags"] == ["Metrics"]
    assert "security" not in pub_op

    schemas = spec["components"]["schemas"]
    assert "HTTPValidationError" not in schemas
    for name in (
        "RealtimeSnapshot",
        "HistoricalMetricsResponse",
        "PublicMetricsResponse",
        "ExportMetricsJsonResponse",
    ):
        assert "example" in schemas[name], f"Falta example em {name}"


def test_sanitize_csv_cell_protects_against_formula_injection():
    for dangerous in (
        "=SUM(A1:A2)",
        "+cmd|' /C calc'!A0",
        "-2+3",
        "@SUM(1+1)",
        "\t=1+1",
        "\r=1+1",
        " =1+1",
        "   -cmd",
    ):
        assert _sanitize_csv_cell(dangerous) == f"'{dangerous}"

    for safe in ("", "/projects", "app_mobile", "interacao_tela", "42"):
        assert _sanitize_csv_cell(safe) == safe


async def test_export_csv_sanitizes_formula_injection_and_streams(
    seeded_app,
    test_settings: GatewaySettings,
):
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    malicious_rows = [
        HistoricalMetricRow(
            bucket=now - timedelta(hours=1),
            category="interacao_tela",
            source="app_mobile",
            screen_name="=HYPERLINK(\"http://evil\", \"click\")",
            event_ref_id=" +1+1",
            quiz_profile="@evil",
            event_count=15,
            visitor_count_sum=0,
            avg_duration_seconds=1.5,
        )
    ]
    repo = FakeMetricsRepo(malicious_rows)
    seeded_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=repo, clock=lambda: now
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        headers = await _login_headers(
            ac,
            test_settings.admin_initial_email,
            test_settings.admin_initial_password.get_secret_value(),
        )
        csv_resp = await ac.get(
            "/api/v1/admin/metrics/export",
            params={"format": "csv", "granularity": "hour"},
            headers=headers,
        )
        assert csv_resp.status_code == 200
        rows = list(csv.reader(io.StringIO(csv_resp.text)))
        assert len(rows) == 2
        assert rows[1][3].startswith("'=HYPERLINK(")
        assert rows[1][4].startswith("' +1+1")
        assert rows[1][5] == "'@evil"


async def test_export_csv_returns_422_before_streaming_when_range_is_invalid(
    seeded_app,
    test_settings: GatewaySettings,
):
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    seeded_app.dependency_overrides[get_metrics_service] = lambda: MetricsService(
        repo=FakeMetricsRepo([]), clock=lambda: now
    )

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        headers = await _login_headers(
            ac,
            test_settings.admin_initial_email,
            test_settings.admin_initial_password.get_secret_value(),
        )
        resp = await ac.get(
            "/api/v1/admin/metrics/export",
            params={
                "format": "csv",
                "granularity": "hour",
                "from": (now - timedelta(days=200)).isoformat(),
                "to": now.isoformat(),
            },
            headers=headers,
        )
        assert resp.status_code == 422
        assert resp.json()["error"]["code"] == "validation_error"


async def test_metrics_repository_applies_defensive_row_limit():
    pool = CapturingPool()
    repo = MetricsRepository(pool, max_rows=500)  # type: ignore[arg-type]
    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    start = now - timedelta(hours=24)

    await repo.query_historical_metrics(granularity="hour", from_dt=start, to_dt=now)
    sql_hist, args_hist = pool.queries[-1]
    assert "LIMIT" in sql_hist
    assert 500 in args_hist

    default_repo = MetricsRepository(pool)  # type: ignore[arg-type]
    await default_repo.query_aggregated_metrics(
        granularity="day", from_dt=start, to_dt=now, min_group_size=10
    )
    sql_agg, args_agg = pool.queries[-1]
    assert "LIMIT" in sql_agg
    assert DEFAULT_MAX_METRIC_ROWS in args_agg


async def test_admin_metrics_enforce_https_when_enabled(
    users_repo,
    fake_pool,
):
    https_settings = GatewaySettings(
        jwt_secret="https-test-secret-key-with-more-than-32-bytes",
        admin_initial_password="HardenedPassword@2026",
        require_https_admin=True,
    )
    https_auth_service = AuthService(users_repo=users_repo, settings=https_settings)
    await https_auth_service.ensure_initial_admin()

    now = datetime(2026, 12, 5, 18, 0, 0, tzinfo=UTC)
    repo = FakeMetricsRepo(_sample_rows(now))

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
        login_resp = await ac.post(
            "/api/v1/auth/login",
            headers={"X-Forwarded-Proto": "https"},
            json={
                "email": https_settings.admin_initial_email,
                "password": https_settings.admin_initial_password.get_secret_value(),
            },
        )
        assert login_resp.status_code == 200
        token = login_resp.json()["access_token"]
        auth_headers = {"Authorization": f"Bearer {token}"}

        for path in (
            "/api/v1/admin/metrics/realtime",
            "/api/v1/admin/metrics/historical",
            "/api/v1/admin/metrics/export?format=json",
        ):
            blocked = await ac.get(path, headers=auth_headers)
            assert blocked.status_code == 403
            assert blocked.json()["error"]["code"] == "https_required"

            allowed = await ac.get(
                path,
                headers={**auth_headers, "X-Forwarded-Proto": "https"},
            )
            assert allowed.status_code == 200
