import asyncio
import io
import json
import logging
import os
import socket
import uuid
from contextlib import AsyncExitStack
from datetime import UTC, datetime, timedelta, timezone
from urllib.parse import parse_qsl, urlencode, urlparse, urlunparse

import asyncpg
import paho.mqtt.client as mqtt
import pytest
from ingestor.config import IngestorConfig
from ingestor.logging_config import JsonLogFormatter
from ingestor.processor import MessageProcessor, ProcessingStatus
from ingestor.repository import INSERT_TELEMETRY_EVENT_SQL, TelemetryRepository
from ingestor.service import IngestorService
from paho.mqtt.enums import CallbackAPIVersion
from schemas import EventCategory, EventSource, TelemetryEvent

APP_USER = os.getenv("MQTT_APP_USER", "app_user")
APP_PASS = os.getenv("MQTT_APP_PASSWORD", "app_pass_dev")

pytestmark = pytest.mark.integration


def _with_application_name(dsn: str, app_name: str) -> str:
    parsed = urlparse(dsn)
    query = dict(parse_qsl(parsed.query, keep_blank_values=True))
    query["application_name"] = app_name
    return urlunparse(parsed._replace(query=urlencode(query)))


def _is_tcp_reachable(host: str, port: int, timeout: float = 1.0) -> bool:
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True
    except OSError:
        return False


def _make_event(
    *,
    event_id: str | None = None,
    session_id: str | None = None,
    timestamp: datetime | None = None,
    source: EventSource = EventSource.APP_MOBILE,
    category: EventCategory = EventCategory.INTERACAO_TELA,
    payload: dict | None = None,
) -> TelemetryEvent:
    return TelemetryEvent(
        schema_version="1.0",
        timestamp=timestamp or datetime.now(UTC),
        event_id=event_id or str(uuid.uuid4()),
        session_id=session_id or str(uuid.uuid4()),
        source=source,
        category=category,
        payload=payload if payload is not None else {"screen_name": "cursos", "duration_seconds": 4.5},
    )


def _make_json_logger(name: str) -> tuple[logging.Logger, io.StringIO]:
    stream = io.StringIO()
    logger = logging.getLogger(name)
    logger.handlers.clear()
    logger.propagate = False
    logger.setLevel(logging.DEBUG)
    handler = logging.StreamHandler(stream)
    handler.setFormatter(JsonLogFormatter())
    logger.addHandler(handler)
    return logger, stream


def _publish_mqtt(host: str, port: int, topic: str, payload: bytes | str, qos: int = 1) -> None:
    client = mqtt.Client(callback_api_version=CallbackAPIVersion.VERSION2)
    client.username_pw_set(APP_USER, APP_PASS)
    client.connect(host, port, keepalive=10)
    client.loop_start()
    try:
        info = client.publish(topic, payload, qos=qos)
        info.wait_for_publish(timeout=5.0)
        assert info.rc == mqtt.MQTT_ERR_SUCCESS
        assert info.is_published(), "Timeout aguardando PUBACK do broker MQTT"
    finally:
        client.disconnect()
        client.loop_stop()


@pytest.fixture
async def db_dsn() -> str:
    dsn = IngestorConfig.from_env().database_url
    try:
        conn = await asyncpg.connect(dsn=dsn, timeout=2.0)
    except (asyncpg.PostgresError, asyncpg.InterfaceError, OSError, TimeoutError) as exc:
        pytest.skip(f"TimescaleDB indisponível em {dsn.split('@')[-1]} ({exc}); inicie com make up-infra")
    try:
        table = await conn.fetchval("SELECT to_regclass('public.telemetry_events')")
    finally:
        await conn.close()
    if table is None:
        pytest.skip("Tabela telemetry_events ausente no banco configurado (execute init-timescaledb.sql)")
    return dsn


@pytest.fixture
def broker_config() -> IngestorConfig:
    cfg = IngestorConfig.from_env()
    if not _is_tcp_reachable(cfg.mqtt_host, cfg.mqtt_port):
        pytest.skip(
            f"Broker MQTT indisponível em {cfg.mqtt_host}:{cfg.mqtt_port} (inicie com make up-infra)"
        )
    return cfg


@pytest.fixture
async def cleanup_event_ids(db_dsn: str):
    created_ids: list[uuid.UUID] = []
    yield created_ids
    if created_ids:
        conn = await asyncpg.connect(dsn=db_dsn)
        try:
            await conn.execute(
                "DELETE FROM telemetry_events WHERE event_id = ANY($1::uuid[])",
                created_ids,
            )
        finally:
            await conn.close()


@pytest.fixture
async def telemetry_repository(db_dsn: str):
    repo = TelemetryRepository(dsn=db_dsn, min_size=1, max_size=5, command_timeout=5.0)
    await repo.connect()
    try:
        yield repo
    finally:
        await repo.close()


async def test_repository_persists_and_reads_back_telemetry_event(
    telemetry_repository: TelemetryRepository,
    db_dsn: str,
    cleanup_event_ids: list[uuid.UUID],
):
    event = _make_event(
        payload={"screen_name": "graduação", "duration_seconds": 7.25, "tags": ["dsm", "iot"]},
    )
    cleanup_event_ids.append(uuid.UUID(event.event_id))

    inserted = await telemetry_repository.insert_event(event)
    assert inserted is True

    conn = await asyncpg.connect(dsn=db_dsn)
    try:
        row = await conn.fetchrow(
            """
            SELECT event_id, timestamp, session_id, source, category, payload::text, created_at
            FROM telemetry_events
            WHERE event_id = $1
            """,
            uuid.UUID(event.event_id),
        )
    finally:
        await conn.close()

    assert row is not None
    assert str(row["event_id"]) == event.event_id
    assert row["timestamp"] == event.timestamp
    assert str(row["session_id"]) == event.session_id
    assert row["source"] == event.source.value
    assert row["category"] == event.category.value
    assert json.loads(row["payload"]) == event.payload
    assert row["created_at"] is not None


async def test_repository_deduplicates_identical_and_timezone_equivalent_events(
    telemetry_repository: TelemetryRepository,
    db_dsn: str,
    cleanup_event_ids: list[uuid.UUID],
):
    shared_id = str(uuid.uuid4())
    utc_ts = datetime.now(UTC).replace(microsecond=0)
    brt_ts = utc_ts.astimezone(timezone(timedelta(hours=-3)))

    event_utc = _make_event(event_id=shared_id, timestamp=utc_ts)
    event_brt = _make_event(event_id=shared_id, timestamp=brt_ts)
    cleanup_event_ids.append(uuid.UUID(shared_id))

    first = await telemetry_repository.insert_event(event_utc)
    second = await telemetry_repository.insert_event(event_utc)
    third = await telemetry_repository.insert_event(event_brt)

    assert [first, second, third] == [True, False, False]

    conn = await asyncpg.connect(dsn=db_dsn)
    try:
        count = await conn.fetchval(
            "SELECT count(*) FROM telemetry_events WHERE event_id = $1",
            uuid.UUID(shared_id),
        )
    finally:
        await conn.close()

    assert count == 1


async def test_repository_concurrent_inserts_preserve_idempotency(
    telemetry_repository: TelemetryRepository,
    db_dsn: str,
    cleanup_event_ids: list[uuid.UUID],
):
    unique_events = [_make_event() for _ in range(10)]
    cleanup_event_ids.extend(uuid.UUID(e.event_id) for e in unique_events)

    results = await asyncio.gather(
        *(telemetry_repository.insert_event(event) for event in [*unique_events, *unique_events])
    )

    assert results.count(True) == len(unique_events)
    assert results.count(False) == len(unique_events)

    conn = await asyncpg.connect(dsn=db_dsn)
    try:
        count = await conn.fetchval(
            "SELECT count(*) FROM telemetry_events WHERE event_id = ANY($1::uuid[])",
            [uuid.UUID(e.event_id) for e in unique_events],
        )
    finally:
        await conn.close()

    assert count == len(unique_events)


async def test_repository_command_timeout_raises_and_recovers_after_lock_release(
    db_dsn: str,
    cleanup_event_ids: list[uuid.UUID],
):
    event = _make_event()
    cleanup_event_ids.append(uuid.UUID(event.event_id))

    async with AsyncExitStack() as stack:
        repo = TelemetryRepository(dsn=db_dsn, min_size=1, max_size=2, command_timeout=0.5)
        await repo.connect()
        stack.push_async_callback(repo.close)

        blocker_conn = await asyncpg.connect(dsn=db_dsn)
        stack.push_async_callback(blocker_conn.close)

        # Uma transação aberta inserindo a mesma PK bloqueia ON CONFLICT DO NOTHING
        # apenas nessa tupla, permitindo testar timeout real sem bloquear a tabela.
        tx = blocker_conn.transaction()
        await tx.start()
        try:
            await blocker_conn.execute(
                INSERT_TELEMETRY_EVENT_SQL,
                uuid.UUID(event.event_id),
                event.timestamp,
                uuid.UUID(event.session_id),
                event.source.value,
                event.category.value,
                json.dumps(event.payload),
            )
            with pytest.raises(TimeoutError):
                await repo.insert_event(event)
        finally:
            await tx.rollback()

        recovered = await repo.insert_event(event)
        assert recovered is True


async def test_repository_recovers_after_backend_connection_termination(
    db_dsn: str,
    cleanup_event_ids: list[uuid.UUID],
):
    first_event = _make_event()
    second_event = _make_event()
    cleanup_event_ids.extend([uuid.UUID(first_event.event_id), uuid.UUID(second_event.event_id)])
    app_name = f"ingestor-term-test-{uuid.uuid4().hex[:8]}"
    tagged_dsn = _with_application_name(db_dsn, app_name)

    async with AsyncExitStack() as stack:
        repo = TelemetryRepository(dsn=tagged_dsn, min_size=1, max_size=1, command_timeout=5.0)
        await repo.connect()
        stack.push_async_callback(repo.close)

        admin_conn = await asyncpg.connect(dsn=db_dsn)
        stack.push_async_callback(admin_conn.close)

        assert await repo.insert_event(first_event) is True

        old_pid = await admin_conn.fetchval(
            "SELECT pid FROM pg_stat_activity WHERE application_name = $1",
            app_name,
        )
        assert old_pid is not None

        # O segundo argumento (5000 ms) torna pg_terminate_backend síncrono no PG 16.
        terminated = await admin_conn.fetchval("SELECT pg_terminate_backend($1, 5000)", old_pid)
        assert terminated is True

        try:
            persisted = await repo.insert_event(second_event)
        except (
            asyncpg.PostgresError,
            asyncpg.InterfaceError,
            asyncpg.InternalClientError,
            OSError,
        ):
            persisted = await repo.insert_event(second_event)

        assert persisted is True

        new_pid = await admin_conn.fetchval(
            "SELECT pid FROM pg_stat_activity WHERE application_name = $1",
            app_name,
        )
        assert new_pid is not None
        assert new_pid != old_pid


async def test_processor_integration_with_real_timescaledb(
    telemetry_repository: TelemetryRepository,
    db_dsn: str,
    cleanup_event_ids: list[uuid.UUID],
):
    event = _make_event()
    cleanup_event_ids.append(uuid.UUID(event.event_id))
    logger, _ = _make_json_logger("test.ingestor.integration.processor")
    processor = MessageProcessor(repository=telemetry_repository, logger=logger)

    raw_valid = event.model_dump_json().encode("utf-8")
    first = await processor.process_message("dsm/prod/app/interacao/tela", raw_valid)
    duplicate = await processor.process_message("dsm/prod/app/interacao/tela", raw_valid)
    malformed = await processor.process_message("dsm/prod/app/interacao/tela", b"{not-json")

    assert [first, duplicate, malformed] == [
        ProcessingStatus.PERSISTED,
        ProcessingStatus.DUPLICATE_IGNORED,
        ProcessingStatus.DISCARDED,
    ]

    conn = await asyncpg.connect(dsn=db_dsn)
    try:
        count = await conn.fetchval(
            "SELECT count(*) FROM telemetry_events WHERE event_id = $1",
            uuid.UUID(event.event_id),
        )
    finally:
        await conn.close()

    assert count == 1


async def test_ingestor_service_end_to_end_mqtt_to_timescaledb(
    db_dsn: str,
    broker_config: IngestorConfig,
    cleanup_event_ids: list[uuid.UUID],
):
    run_id = uuid.uuid4().hex[:10]
    topic_prefix = f"dsm/prod/app/integration/{run_id}"
    events_topic = f"{topic_prefix}/events"
    status_topic = f"{topic_prefix}/status"

    cfg = IngestorConfig(
        database_url=db_dsn,
        mqtt_host=broker_config.mqtt_host,
        mqtt_port=broker_config.mqtt_port,
        mqtt_username=broker_config.mqtt_username,
        mqtt_password=broker_config.mqtt_password,
        mqtt_topic=f"{topic_prefix}/#",
        mqtt_qos=1,
        reconnect_initial_delay=0.1,
        reconnect_max_delay=0.5,
    )

    event_1 = _make_event(payload={"screen_name": "cursos", "run_id": run_id})
    event_2 = _make_event(payload={"screen_name": "projetos", "run_id": run_id})
    cleanup_event_ids.extend([uuid.UUID(event_1.event_id), uuid.UUID(event_2.event_id)])

    logger, stream = _make_json_logger(f"test.ingestor.e2e.{run_id}")
    repository = TelemetryRepository(dsn=db_dsn, min_size=1, max_size=3, command_timeout=5.0)
    service = IngestorService(config=cfg, repository=repository, logger=logger)
    stop_event = asyncio.Event()
    service_task = asyncio.create_task(service.run(stop_event=stop_event))

    def _logged_events() -> list[str]:
        raw = stream.getvalue().strip()
        if not raw:
            return []
        return [json.loads(line)["event"] for line in raw.splitlines()]

    async def _wait_for_condition(predicate, timeout: float = 10.0) -> bool:
        deadline = asyncio.get_running_loop().time() + timeout
        while asyncio.get_running_loop().time() < deadline:
            if predicate():
                return True
            await asyncio.sleep(0.05)
        return False

    try:
        subscribed = await _wait_for_condition(
            lambda: "mqtt_connected_and_subscribed" in _logged_events(),
            timeout=10.0,
        )
        assert subscribed, f"Ingestor não assinou o broker a tempo. Logs: {stream.getvalue()}"

        await asyncio.to_thread(
            _publish_mqtt, cfg.mqtt_host, cfg.mqtt_port, events_topic, b"{invalid-json"
        )
        await asyncio.to_thread(
            _publish_mqtt,
            cfg.mqtt_host,
            cfg.mqtt_port,
            status_topic,
            json.dumps({"status": "online"}),
        )
        await asyncio.to_thread(
            _publish_mqtt,
            cfg.mqtt_host,
            cfg.mqtt_port,
            events_topic,
            event_1.model_dump_json(),
        )
        await asyncio.to_thread(
            _publish_mqtt,
            cfg.mqtt_host,
            cfg.mqtt_port,
            events_topic,
            event_1.model_dump_json(),
        )
        await asyncio.to_thread(
            _publish_mqtt,
            cfg.mqtt_host,
            cfg.mqtt_port,
            events_topic,
            event_2.model_dump_json(),
        )

        processed = await _wait_for_condition(
            lambda: (
                _logged_events().count("event_persisted")
                + _logged_events().count("event_duplicate_ignored")
                >= 3
                and _logged_events().count("event_duplicate_ignored") >= 1
                and _logged_events().count("message_discarded") >= 1
                and _logged_events().count("device_status_received") >= 1
            ),
            timeout=10.0,
        )
        assert processed, f"Eventos esperados não foram processados. Logs: {stream.getvalue()}"
    finally:
        stop_event.set()
        await asyncio.wait_for(service_task, timeout=10.0)

    conn = await asyncpg.connect(dsn=db_dsn)
    try:
        rows = await conn.fetch(
            """
            SELECT event_id, payload::text
            FROM telemetry_events
            WHERE event_id = ANY($1::uuid[])
            """,
            [uuid.UUID(event_1.event_id), uuid.UUID(event_2.event_id)],
        )
    finally:
        await conn.close()

    persisted_by_id = {str(row["event_id"]): json.loads(row["payload"]) for row in rows}
    assert persisted_by_id == {
        event_1.event_id: event_1.payload,
        event_2.event_id: event_2.payload,
    }
