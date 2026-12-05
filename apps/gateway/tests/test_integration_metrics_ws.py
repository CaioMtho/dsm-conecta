from __future__ import annotations

import asyncio
import csv
import io
import json
import os
from datetime import UTC, datetime, timedelta
from uuid import uuid4

import aiomqtt
import asyncpg
import httpx
import pytest
import websockets
from httpx import AsyncClient
from schemas import EventCategory, EventSource, TelemetryEvent
from websockets.exceptions import ConnectionClosedError


def _integration_dsn() -> str:
    return os.getenv(
        "TEST_DATABASE_URL",
        os.getenv(
            "DATABASE_URL",
            "postgresql://dsm_user:dsm_password@127.0.0.1:5432/dsm_conecta",
        ),
    )


def _gateway_base_url() -> str:
    return os.getenv("GATEWAY_BASE_URL", "http://127.0.0.1:80").rstrip("/")


def _gateway_ws_url() -> str:
    base = _gateway_base_url()
    if base.startswith("https://"):
        return "wss://" + base.removeprefix("https://")
    return "ws://" + base.removeprefix("http://")


async def _login_admin(ac: AsyncClient) -> str:
    email = os.getenv("ADMIN_INITIAL_EMAIL", "coordenacao@fatec.sp.gov.br")
    password = os.getenv("ADMIN_INITIAL_PASSWORD", "Admin@DSM2026")
    resp = await ac.post(
        "/api/v1/auth/login",
        json={"email": email, "password": password},
    )
    assert resp.status_code == 200, resp.text
    return str(resp.json()["access_token"])


async def _require_gateway_and_mqtt(base_url: str, mqtt_host: str, mqtt_port: int) -> None:
    try:
        async with AsyncClient(base_url=base_url, timeout=5.0, trust_env=False) as ac:
            health = await ac.get("/health")
            assert health.status_code == 200
    except (OSError, httpx.HTTPError, AssertionError) as exc:
        if os.getenv("CI_REQUIRE_INTEGRATION") == "1":
            pytest.fail(f"Gateway/Nginx indisponível em CI_REQUIRE_INTEGRATION=1: {exc}")
        pytest.skip(f"Gateway/Nginx indisponível localmente: {exc}")

    try:
        reader, writer = await asyncio.wait_for(
            asyncio.open_connection(mqtt_host, mqtt_port),
            timeout=2.0,
        )
        writer.close()
        await writer.wait_closed()
        del reader
    except (OSError, TimeoutError) as exc:
        if os.getenv("CI_REQUIRE_INTEGRATION") == "1":
            pytest.fail(f"Broker MQTT indisponível em CI_REQUIRE_INTEGRATION=1: {exc}")
        pytest.skip(f"Broker MQTT indisponível localmente: {exc}")


async def _require_db(dsn: str) -> asyncpg.Connection:
    try:
        return await asyncpg.connect(dsn, timeout=3.0)
    except (OSError, asyncpg.PostgresError, TimeoutError) as exc:
        if os.getenv("CI_REQUIRE_INTEGRATION") == "1":
            pytest.fail(f"TimescaleDB indisponível em CI_REQUIRE_INTEGRATION=1: {exc}")
        pytest.skip(f"TimescaleDB indisponível localmente: {exc}")
        raise  # pragma: no cover


@pytest.mark.integration
async def test_ws_channels_and_mqtt_realtime_through_nginx():
    base_url = _gateway_base_url()
    ws_base = _gateway_ws_url()
    mqtt_host = os.getenv("MQTT_BROKER_HOST", "127.0.0.1")
    mqtt_port = int(os.getenv("MQTT_BROKER_PORT", "1883"))
    mqtt_user = os.getenv("MQTT_SIMULATOR_USER", "simulator_user")
    mqtt_password = os.getenv("MQTT_SIMULATOR_PASSWORD", "simulator_pass_dev")

    await _require_gateway_and_mqtt(base_url, mqtt_host, mqtt_port)

    async with AsyncClient(base_url=base_url, timeout=5.0, trust_env=False) as ac:
        token = await _login_admin(ac)

    # Sem token -> 1008
    with pytest.raises(ConnectionClosedError) as exc_unauth:
        async with websockets.connect(
            f"{ws_base}/api/v1/ws/metrics?window=5m", proxy=None
        ) as ws:
            await ws.recv()
    assert exc_unauth.value.rcvd is not None
    assert exc_unauth.value.rcvd.code == 1008

    # Janela inválida -> 1008
    with pytest.raises(ConnectionClosedError) as exc_bad_win:
        async with websockets.connect(
            f"{ws_base}/api/v1/ws/metrics?window=invalid&token={token}", proxy=None
        ) as ws:
            await ws.recv()
    assert exc_bad_win.value.rcvd is not None
    assert exc_bad_win.value.rcvd.code == 1008

    # Canal admin + público simultâneos recebendo eventos reais via Mosquitto
    unique_event_ref = str(uuid4())
    session_id = str(uuid4())
    async with (
        websockets.connect(
            f"{ws_base}/api/v1/ws/metrics?window=5m&token={token}", proxy=None
        ) as admin_ws,
        websockets.connect(
            f"{ws_base}/api/v1/ws/public-metrics?window=5m", proxy=None
        ) as public_ws,
    ):
        admin_snap = json.loads(await asyncio.wait_for(admin_ws.recv(), timeout=5.0))
        public_snap = json.loads(await asyncio.wait_for(public_ws.recv(), timeout=5.0))
        assert admin_snap["type"] == "snapshot"
        assert public_snap["type"] == "snapshot"

        async with aiomqtt.Client(
            hostname=mqtt_host,
            port=mqtt_port,
            username=mqtt_user,
            password=mqtt_password,
        ) as mqtt_client:
            # Publica 3 eventos (< 10) -> visível no admin, suprimido no público
            for _ in range(3):
                ev = TelemetryEvent(
                    schema_version="1.0",
                    timestamp=datetime.now(UTC),
                    event_id=str(uuid4()),
                    session_id=session_id,
                    source=EventSource.SENSOR_SIMULATOR,
                    category=EventCategory.PRESENCA_EVENTO,
                    payload={"event_id": unique_event_ref, "method": "qr_code"},
                )
                await mqtt_client.publish(
                    "dsm/prod/totem/presenca/evento",
                    payload=ev.model_dump_json().encode("utf-8"),
                    qos=1,
                )

            admin_count = 0
            deadline = asyncio.get_running_loop().time() + 10.0
            while admin_count < 3 and asyncio.get_running_loop().time() < deadline:
                frame = json.loads(
                    await asyncio.wait_for(admin_ws.recv(), timeout=5.0)
                )
                if frame["type"] == "metrics_update":
                    admin_count = frame["data"]["event_checkins"].get(
                        unique_event_ref, 0
                    )
            assert admin_count == 3

            # Confirma supressão RN08 (< 10) no canal público
            pub_frame = json.loads(
                await asyncio.wait_for(public_ws.recv(), timeout=5.0)
            )
            assert pub_frame["type"] == "metrics_update"
            assert unique_event_ref not in pub_frame["data"]["event_checkins"]

            # Publica mais 7 eventos -> total 10 -> aparece no canal público
            for _ in range(7):
                ev = TelemetryEvent(
                    schema_version="1.0",
                    timestamp=datetime.now(UTC),
                    event_id=str(uuid4()),
                    session_id=session_id,
                    source=EventSource.SENSOR_SIMULATOR,
                    category=EventCategory.PRESENCA_EVENTO,
                    payload={"event_id": unique_event_ref, "method": "qr_code"},
                )
                await mqtt_client.publish(
                    "dsm/prod/totem/presenca/evento",
                    payload=ev.model_dump_json().encode("utf-8"),
                    qos=1,
                )

            pub_count = 0
            deadline = asyncio.get_running_loop().time() + 10.0
            while pub_count < 10 and asyncio.get_running_loop().time() < deadline:
                frame = json.loads(
                    await asyncio.wait_for(public_ws.recv(), timeout=5.0)
                )
                if frame["type"] == "metrics_update":
                    pub_count = frame["data"]["event_checkins"].get(
                        unique_event_ref, 0
                    )
            assert pub_count == 10


@pytest.mark.integration
async def test_historical_public_and_export_endpoints_against_timescaledb():
    base_url = _gateway_base_url()
    dsn = _integration_dsn()
    conn = await _require_db(dsn)

    # Usa janela isolada no passado recente (dentro de 30 dias) para não colidir com outros testes
    target_bucket = datetime.now(UTC).replace(minute=0, second=0, microsecond=0) - timedelta(
        days=2
    )
    high_screen = f"/it-high-{uuid4().hex[:8]}"
    low_screen = f"/it-low-{uuid4().hex[:8]}"
    inserted_ids: list[str] = []

    try:
        try:
            async with AsyncClient(
                base_url=base_url, timeout=5.0, trust_env=False
            ) as ac:
                health = await ac.get("/health")
                assert health.status_code == 200
        except (OSError, httpx.HTTPError, AssertionError) as exc:
            if os.getenv("CI_REQUIRE_INTEGRATION") == "1":
                pytest.fail(
                    f"Gateway/Nginx indisponível em CI_REQUIRE_INTEGRATION=1: {exc}"
                )
            pytest.skip(f"Gateway/Nginx indisponível localmente: {exc}")

        session_id = uuid4()
        for idx in range(12):
            eid = uuid4()
            inserted_ids.append(str(eid))
            await conn.execute(
                """
                INSERT INTO telemetry_events
                    (event_id, timestamp, session_id, source, category, payload)
                VALUES ($1, $2, $3, $4, $5, $6::jsonb)
                """,
                eid,
                target_bucket + timedelta(minutes=idx),
                session_id,
                "app_mobile",
                "interacao_tela",
                json.dumps({"screen_name": high_screen, "duration_seconds": 4.0}),
            )

        for idx in range(4):
            eid = uuid4()
            inserted_ids.append(str(eid))
            await conn.execute(
                """
                INSERT INTO telemetry_events
                    (event_id, timestamp, session_id, source, category, payload)
                VALUES ($1, $2, $3, $4, $5, $6::jsonb)
                """,
                eid,
                target_bucket + timedelta(minutes=20 + idx),
                session_id,
                "app_mobile",
                "interacao_tela",
                json.dumps({"screen_name": low_screen, "duration_seconds": 2.0}),
            )

        # Refresh contínuo das materialized views (autocommit no asyncpg fora de transação)
        refresh_start = target_bucket - timedelta(days=1)
        refresh_end = target_bucket + timedelta(days=2)
        await conn.execute(
            "CALL refresh_continuous_aggregate('telemetry_hourly', $1::timestamptz, $2::timestamptz)",
            refresh_start,
            refresh_end,
        )
        await conn.execute(
            "CALL refresh_continuous_aggregate('telemetry_daily', $1::timestamptz, $2::timestamptz)",
            refresh_start,
            refresh_end,
        )

        async with AsyncClient(base_url=base_url, timeout=10.0, trust_env=False) as ac:
            token = await _login_admin(ac)
            headers = {"Authorization": f"Bearer {token}"}
            params_range = {
                "from": (target_bucket - timedelta(hours=1)).isoformat(),
                "to": (target_bucket + timedelta(hours=2)).isoformat(),
            }

            hist_resp = await ac.get(
                "/api/v1/admin/metrics/historical",
                params={"granularity": "hour", **params_range},
                headers=headers,
            )
            assert hist_resp.status_code == 200
            hist_screens = {item["screen_name"] for item in hist_resp.json()["items"]}
            assert high_screen in hist_screens
            assert low_screen in hist_screens

            pub_resp = await ac.get(
                "/api/v1/metrics/public",
                params={"granularity": "hour", **params_range},
            )
            assert pub_resp.status_code == 200
            pub_data = pub_resp.json()
            assert pub_data["privacy_policy"] == {
                "min_group_size": 10,
                "anonymized": True,
            }
            pub_screens = {item["screen_name"]: item["event_count"] for item in pub_data["items"]}
            assert pub_screens.get(high_screen) == 12
            assert low_screen not in pub_screens

            csv_resp = await ac.get(
                "/api/v1/admin/metrics/export",
                params={
                    "format": "csv",
                    "granularity": "day",
                    "public_only": "true",
                    "from": (target_bucket - timedelta(days=1)).isoformat(),
                    "to": (target_bucket + timedelta(days=2)).isoformat(),
                },
                headers=headers,
            )
            assert csv_resp.status_code == 200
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
            csv_screens = {r[3] for r in rows[1:]}
            assert high_screen in csv_screens
            assert low_screen not in csv_screens

            json_resp = await ac.get(
                "/api/v1/admin/metrics/export",
                params={
                    "format": "json",
                    "granularity": "hour",
                    "public_only": "false",
                    **params_range,
                },
                headers=headers,
            )
            assert json_resp.status_code == 200
            json_screens = {item["screen_name"] for item in json_resp.json()["items"]}
            assert high_screen in json_screens
            assert low_screen in json_screens
    finally:
        if inserted_ids:
            await conn.execute(
                "DELETE FROM telemetry_events WHERE event_id = ANY($1::uuid[])",
                inserted_ids,
            )
            refresh_start = target_bucket - timedelta(days=1)
            refresh_end = target_bucket + timedelta(days=2)
            await conn.execute(
                "CALL refresh_continuous_aggregate('telemetry_hourly', $1::timestamptz, $2::timestamptz)",
                refresh_start,
                refresh_end,
            )
            await conn.execute(
                "CALL refresh_continuous_aggregate('telemetry_daily', $1::timestamptz, $2::timestamptz)",
                refresh_start,
                refresh_end,
            )
        await conn.close()
