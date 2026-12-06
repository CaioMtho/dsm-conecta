import asyncio
import io
import json
import logging
import uuid
from contextlib import asynccontextmanager
from datetime import UTC, datetime, timedelta, timezone
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, MagicMock
from uuid import UUID

import aiomqtt
import pytest
from ingestor.config import IngestorConfig
from ingestor.dedup_cache import SlidingWindowDeduplicationCache
from ingestor.logging_config import JsonLogFormatter
from ingestor.processor import MessageProcessor, ProcessingStatus
from ingestor.repository import INSERT_TELEMETRY_EVENTS_BATCH_SQL, TelemetryRepository
from ingestor.service import IngestorService
from schemas import EventCategory, EventSource, TelemetryEvent

VALID_SESSION_ID = "6ba7b810-9dad-11d1-80b4-00c04fd430c8"
SHARED_TOPIC = "$share/ingestors/dsm/prod/#"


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


def _parse_json_logs(stream: io.StringIO) -> list[dict]:
    content = stream.getvalue().strip()
    if not content:
        return []
    return [json.loads(line) for line in content.splitlines()]


def _make_event(
    event_id: str | None = None,
    *,
    timestamp: datetime | None = None,
    payload: dict | None = None,
) -> TelemetryEvent:
    return TelemetryEvent.model_construct(
        schema_version="1.0",
        timestamp=timestamp or datetime(2026, 11, 21, 18, 0, 0, tzinfo=UTC),
        event_id=event_id or str(uuid.uuid4()),
        session_id=VALID_SESSION_ID,
        source=EventSource.APP_MOBILE,
        category=EventCategory.INTERACAO_TELA,
        payload=payload if payload is not None else {"screen_name": "cursos"},
    )


def _make_payload_bytes(
    event_id: str,
    *,
    timestamp: str = "2026-11-21T18:00:00Z",
    source: str = "app_mobile",
) -> bytes:
    return json.dumps(
        {
            "schema_version": "1.0",
            "timestamp": timestamp,
            "event_id": event_id,
            "session_id": VALID_SESSION_ID,
            "source": source,
            "category": "interacao_tela",
            "payload": {"screen_name": "home"},
        }
    ).encode("utf-8")


class _FakeClock:
    def __init__(self, initial: float = 100.0) -> None:
        self.now = initial

    def __call__(self) -> float:
        return self.now

    def advance(self, seconds: float) -> None:
        self.now += seconds


class _FakeBatchPool:
    def __init__(self, existing_keys: set[tuple[UUID, datetime]] | None = None) -> None:
        self.existing_keys: set[tuple[UUID, datetime]] = set(existing_keys or set())
        self.acquire_calls = 0
        self.fetch_calls = 0
        self.connection = AsyncMock()
        self.connection.fetch = AsyncMock(side_effect=self._fake_fetch)
        self.close = AsyncMock()
        self.terminate = MagicMock()

    async def _fake_fetch(
        self,
        _sql: str,
        event_ids: list[UUID],
        timestamps: list[datetime],
        *_rest,
    ) -> list[dict[str, object]]:
        self.fetch_calls += 1
        inserted_rows: list[dict[str, object]] = []
        for eid, ts in zip(event_ids, timestamps, strict=True):
            eid_uuid = eid if isinstance(eid, UUID) else UUID(str(eid))
            ts_utc = ts.astimezone(UTC)
            key = (eid_uuid, ts_utc)
            if key not in self.existing_keys:
                self.existing_keys.add(key)
                inserted_rows.append({"event_id": eid_uuid, "timestamp": ts_utc})
        return inserted_rows

    @asynccontextmanager
    async def acquire(self):
        self.acquire_calls += 1
        yield self.connection


class _BlockingBatchRepository:
    def __init__(self) -> None:
        self.first_batch_started = asyncio.Event()
        self.allow_first_batch = asyncio.Event()
        self.batch_calls: list[int] = []
        self.persisted_ids: list[str] = []
        self.call_order: list[str] = []
        self._first_batch = True

    async def connect(self) -> None:
        return None

    async def close(self) -> None:
        self.call_order.append("close")

    async def insert_event(self, event: TelemetryEvent) -> bool:
        self.persisted_ids.append(event.event_id)
        self.call_order.append("insert_single")
        return True

    async def insert_events_batch(self, events: list[TelemetryEvent]) -> list[bool]:
        if not events:
            return []
        if self._first_batch:
            self._first_batch = False
            self.first_batch_started.set()
            await self.allow_first_batch.wait()
        self.batch_calls.append(len(events))
        self.call_order.append("insert_batch")
        self.persisted_ids.extend(event.event_id for event in events)
        return [True] * len(events)


class _FakeStreamMqttClient:
    def __init__(
        self,
        *,
        messages: list[SimpleNamespace],
        hold_open: bool = True,
        yield_delay: float = 0.0,
    ) -> None:
        self._messages = list(messages)
        self._hold_open = hold_open
        self._yield_delay = yield_delay
        self.subscribe = AsyncMock(return_value=(1,))
        self.yielded_count = 0
        self.all_yielded = asyncio.Event()
        self.exited = False

    async def __aenter__(self):
        return self

    async def __aexit__(self, exc_type, exc, tb) -> None:
        self.exited = True

    @property
    def messages(self):
        return self._iter_messages()

    async def _iter_messages(self):
        for msg in self._messages:
            if self._yield_delay > 0:
                await asyncio.sleep(self._yield_delay)
            self.yielded_count += 1
            yield msg
        self.all_yielded.set()
        if self._hold_open:
            await asyncio.Future()


class _SharedTimescaleStore:
    def __init__(self) -> None:
        self._lock = asyncio.Lock()
        self.rows: dict[tuple[UUID, datetime], TelemetryEvent] = {}

    async def connect(self) -> None:
        return None

    async def close(self) -> None:
        return None

    async def insert_event(self, event: TelemetryEvent) -> bool:
        results = await self.insert_events_batch([event])
        return results[0]

    async def insert_events_batch(self, events: list[TelemetryEvent]) -> list[bool]:
        async with self._lock:
            await asyncio.sleep(0)
            results: list[bool] = []
            for event in events:
                key = (UUID(event.event_id), event.timestamp.astimezone(UTC))
                if key in self.rows:
                    results.append(False)
                else:
                    self.rows[key] = event
                    results.append(True)
            return results


class _SimulatedMqtt5Broker:
    def __init__(self, expected_subscribers: int) -> None:
        self._expected_subscribers = expected_subscribers
        self._share_groups: dict[tuple[str, str], list[_SimulatedMqtt5Client]] = {}
        self._rr_index: dict[tuple[str, str], int] = {}
        self.all_subscribed = asyncio.Event()
        self.client_kwargs_by_replica: dict[str, dict] = {}
        self.subscribed_topics_by_replica: dict[str, list[str]] = {}
        self.delivery_counts: dict[str, int] = {}

    def register_subscription(self, client: "_SimulatedMqtt5Client", topic: str) -> None:
        self.subscribed_topics_by_replica.setdefault(client.replica_id, []).append(topic)
        if topic.startswith("$share/"):
            _, rest = topic.split("$share/", 1)
            group, topic_filter = rest.split("/", 1)
            key = (group, topic_filter)
            group_clients = self._share_groups.setdefault(key, [])
            group_clients.append(client)
            total = sum(len(clients) for clients in self._share_groups.values())
            if total >= self._expected_subscribers:
                self.all_subscribed.set()

    def publish(self, topic: str, payload: bytes) -> None:
        for (group, topic_filter), clients in self._share_groups.items():
            prefix = topic_filter.removesuffix("#")
            if topic.startswith(prefix) and clients:
                idx = self._rr_index.get((group, topic_filter), 0)
                target = clients[idx % len(clients)]
                self._rr_index[(group, topic_filter)] = idx + 1
                self.delivery_counts[target.replica_id] = (
                    self.delivery_counts.get(target.replica_id, 0) + 1
                )
                target.inbox.put_nowait(SimpleNamespace(topic=topic, payload=payload))


class _SimulatedMqtt5Client:
    def __init__(self, broker: _SimulatedMqtt5Broker, replica_id: str) -> None:
        self._broker = broker
        self.replica_id = replica_id
        self.inbox: asyncio.Queue[SimpleNamespace] = asyncio.Queue()

    async def __aenter__(self):
        return self

    async def __aexit__(self, exc_type, exc, tb) -> None:
        return None

    async def subscribe(self, topic: str, qos: int = 1):
        self._broker.register_subscription(self, topic)
        return (qos,)

    @property
    def messages(self):
        return self._iter_messages()

    async def _iter_messages(self):
        while True:
            yield await self.inbox.get()


def test_insert_events_batch_sql_contract():
    normalized = " ".join(INSERT_TELEMETRY_EVENTS_BATCH_SQL.split()).upper()
    assert "UNNEST" in normalized
    assert "ON CONFLICT (EVENT_ID, TIMESTAMP) DO NOTHING" in normalized
    assert "RETURNING EVENT_ID, TIMESTAMP" in normalized


async def test_insert_events_batch_empty_returns_empty_without_acquiring_connection():
    fake_pool = _FakeBatchPool()
    repo = TelemetryRepository(
        dsn="postgresql://u:p@localhost:5432/db",
        pool_factory=AsyncMock(return_value=fake_pool),
    )
    await repo.connect()

    result = await repo.insert_events_batch([])

    assert result == []
    assert fake_pool.acquire_calls == 0
    assert fake_pool.fetch_calls == 0


async def test_insert_events_batch_before_connect_raises():
    repo = TelemetryRepository(dsn="postgresql://u:p@localhost:5432/db")

    with pytest.raises(RuntimeError, match="Pool"):
        await repo.insert_events_batch([_make_event()])


async def test_insert_events_batch_handles_mixed_new_db_conflict_and_intra_batch_duplicates():
    existing_id = str(uuid.uuid4())
    existing_ts = datetime(2026, 11, 21, 17, 0, 0, tzinfo=UTC)
    new_id_1 = str(uuid.uuid4())
    new_id_2 = str(uuid.uuid4())

    fake_pool = _FakeBatchPool(existing_keys={(UUID(existing_id), existing_ts)})
    repo = TelemetryRepository(
        dsn="postgresql://u:p@localhost:5432/db",
        pool_factory=AsyncMock(return_value=fake_pool),
    )
    await repo.connect()

    batch = [
        _make_event(existing_id, timestamp=existing_ts),
        _make_event(new_id_1, timestamp=datetime(2026, 11, 21, 18, 0, 0, tzinfo=UTC)),
        _make_event(
            new_id_1,
            timestamp=datetime(2026, 11, 21, 15, 0, 0, tzinfo=timezone(timedelta(hours=-3))),
        ),
        _make_event(new_id_2, timestamp=datetime(2026, 11, 21, 18, 5, 0, tzinfo=UTC)),
        _make_event(new_id_1, timestamp=datetime(2026, 11, 21, 18, 0, 0, tzinfo=UTC)),
    ]

    results = await repo.insert_events_batch(batch)

    assert results == [False, True, False, True, False]
    assert fake_pool.fetch_calls == 1
    assert len(fake_pool.existing_keys) == 3


async def test_insert_events_batch_rejects_nan_before_hitting_db():
    fake_pool = _FakeBatchPool()
    repo = TelemetryRepository(
        dsn="postgresql://u:p@localhost:5432/db",
        pool_factory=AsyncMock(return_value=fake_pool),
    )
    await repo.connect()

    batch = [
        _make_event(),
        _make_event(payload={"metric": float("nan")}),
    ]

    with pytest.raises(ValueError, match="NaN|Out of range"):
        await repo.insert_events_batch(batch)

    assert fake_pool.acquire_calls == 0
    assert fake_pool.fetch_calls == 0


async def test_processor_dedup_cache_hit_skips_db_and_logs_cache_layer():
    repo = AsyncMock()
    repo.insert_event.return_value = True
    logger, stream = _make_json_logger("test.conc.proc_cache_hit")
    cache = SlidingWindowDeduplicationCache(max_size=100, ttl_seconds=60.0)
    processor = MessageProcessor(repository=repo, logger=logger, dedup_cache=cache)

    event_id = str(uuid.uuid4())
    raw_utc = _make_payload_bytes(event_id, timestamp="2026-11-21T18:00:00Z")
    raw_offset = _make_payload_bytes(event_id, timestamp="2026-11-21T15:00:00-03:00")

    first = await processor.process_message("dsm/prod/app/interacao/tela", raw_utc)
    second = await processor.process_message("dsm/prod/app/interacao/tela", raw_offset)

    assert first == ProcessingStatus.PERSISTED
    assert second == ProcessingStatus.DUPLICATE_IGNORED
    repo.insert_event.assert_awaited_once()

    logs = _parse_json_logs(stream)
    assert len(logs) == 2
    dup_log = logs[1]
    assert dup_log["event"] == "event_duplicate_ignored"
    assert dup_log["event_id"] == event_id
    assert dup_log["timestamp"]
    assert dup_log["event_timestamp"] == "2026-11-21T18:00:00+00:00"
    assert dup_log["source"] == "app_mobile"
    assert dup_log["dedup_layer"] == "cache"


async def test_processor_db_duplicate_warms_cache_for_subsequent_copy():
    clock = _FakeClock(initial=100.0)
    repo = AsyncMock()
    repo.insert_event.side_effect = [True, False]
    logger, stream = _make_json_logger("test.conc.proc_db_dup")
    cache = SlidingWindowDeduplicationCache(max_size=100, ttl_seconds=10.0, clock=clock)
    processor = MessageProcessor(repository=repo, logger=logger, dedup_cache=cache)

    event_id = str(uuid.uuid4())
    raw = _make_payload_bytes(event_id, timestamp="2026-11-21T18:00:00Z")

    first = await processor.process_message("dsm/prod/app/interacao/tela", raw)
    clock.advance(15.0)
    second = await processor.process_message("dsm/prod/app/interacao/tela", raw)
    third = await processor.process_message("dsm/prod/app/interacao/tela", raw)

    assert first == ProcessingStatus.PERSISTED
    assert second == ProcessingStatus.DUPLICATE_IGNORED
    assert third == ProcessingStatus.DUPLICATE_IGNORED
    assert repo.insert_event.await_count == 2

    logs = _parse_json_logs(stream)
    assert [entry["event"] for entry in logs] == [
        "event_persisted",
        "event_duplicate_ignored",
        "event_duplicate_ignored",
    ]
    assert logs[1]["event_id"] == event_id
    assert logs[1]["timestamp"]
    assert logs[1]["event_timestamp"] == "2026-11-21T18:00:00+00:00"
    assert logs[1]["source"] == "app_mobile"
    assert logs[1]["dedup_layer"] == "database"
    assert logs[2]["dedup_layer"] == "cache"


async def test_processor_does_not_cache_key_when_db_raises_transient_error():
    repo = AsyncMock()
    repo.insert_event.side_effect = [TimeoutError("statement timeout"), True]
    logger, _ = _make_json_logger("test.conc.proc_transient")
    cache = SlidingWindowDeduplicationCache(max_size=100, ttl_seconds=60.0)
    processor = MessageProcessor(repository=repo, logger=logger, dedup_cache=cache)

    event_id = str(uuid.uuid4())
    raw = _make_payload_bytes(event_id)

    first = await processor.process_message("dsm/prod/app/interacao/tela", raw)
    second = await processor.process_message("dsm/prod/app/interacao/tela", raw)

    assert first == ProcessingStatus.PERSISTENCE_ERROR
    assert second == ProcessingStatus.PERSISTED
    assert repo.insert_event.await_count == 2


async def test_service_applies_bounded_queue_backpressure_and_micro_batches():
    config = IngestorConfig(
        database_url="postgresql://dsm_user:dsm_password@localhost:5432/dsm_conecta",
        mqtt_host="broker",
        mqtt_port=1883,
        mqtt_topic=SHARED_TOPIC,
        queue_max_size=2,
        batch_size=4,
        batch_flush_interval_seconds=0.05,
    )
    repo = _BlockingBatchRepository()
    logger, stream = _make_json_logger("test.conc.backpressure")

    event_ids = [str(uuid.uuid4()) for _ in range(8)]
    messages = [
        SimpleNamespace(topic="dsm/prod/app/interacao/tela", payload=_make_payload_bytes(eid))
        for eid in event_ids
    ]
    fake_client = _FakeStreamMqttClient(messages=messages, hold_open=True)
    stop_event = asyncio.Event()

    service = IngestorService(
        config=config,
        repository=repo,
        client_factory=lambda **_: fake_client,
        logger=logger,
    )

    task = asyncio.create_task(service.run(stop_event=stop_event))

    await asyncio.wait_for(repo.first_batch_started.wait(), timeout=1.0)
    deadline = asyncio.get_running_loop().time() + 1.0
    while asyncio.get_running_loop().time() < deadline:
        logs = _parse_json_logs(stream)
        if any(entry["event"] == "backpressure_queue_full" for entry in logs):
            break
        await asyncio.sleep(0.01)

    logs_while_blocked = _parse_json_logs(stream)
    backpressure_logs = [
        entry for entry in logs_while_blocked if entry["event"] == "backpressure_queue_full"
    ]
    assert backpressure_logs
    assert all(entry["level"] == "WARNING" for entry in backpressure_logs)
    assert fake_client.yielded_count < 8

    repo.allow_first_batch.set()

    deadline = asyncio.get_running_loop().time() + 2.0
    while len(repo.persisted_ids) < 8 and asyncio.get_running_loop().time() < deadline:
        await asyncio.sleep(0.01)

    stop_event.set()
    await asyncio.wait_for(task, timeout=1.0)

    assert repo.persisted_ids == event_ids
    assert len(repo.batch_calls) < len(event_ids)
    assert sum(repo.batch_calls) == 8
    assert max(repo.batch_calls) <= config.batch_size


async def test_service_flushes_partial_batch_immediately_on_graceful_shutdown():
    config = IngestorConfig(
        database_url="postgresql://dsm_user:dsm_password@localhost:5432/dsm_conecta",
        mqtt_host="broker",
        mqtt_port=1883,
        mqtt_topic=SHARED_TOPIC,
        queue_max_size=10,
        batch_size=10,
        batch_flush_interval_seconds=5.0,
    )
    repo = _BlockingBatchRepository()
    repo.allow_first_batch.set()
    logger, _ = _make_json_logger("test.conc.shutdown_flush")

    event_ids = [str(uuid.uuid4()) for _ in range(2)]
    messages = [
        SimpleNamespace(topic="dsm/prod/app/interacao/tela", payload=_make_payload_bytes(eid))
        for eid in event_ids
    ]
    fake_client = _FakeStreamMqttClient(messages=messages, hold_open=True)
    stop_event = asyncio.Event()

    service = IngestorService(
        config=config,
        repository=repo,
        client_factory=lambda **_: fake_client,
        logger=logger,
    )

    task = asyncio.create_task(service.run(stop_event=stop_event))
    await asyncio.wait_for(fake_client.all_yielded.wait(), timeout=1.0)
    await asyncio.sleep(0.03)

    stop_event.set()
    await asyncio.wait_for(task, timeout=1.0)

    assert repo.persisted_ids == event_ids
    assert "insert_batch" in repo.call_order
    assert "close" in repo.call_order
    assert repo.call_order.index("insert_batch") < repo.call_order.index("close")


async def test_multi_instance_shared_subscription_deduplicates_concurrent_messages():
    broker = _SimulatedMqtt5Broker(expected_subscribers=3)
    shared_db = _SharedTimescaleStore()

    replica_ids = ["ingestor-1", "ingestor-2", "ingestor-3"]
    services: list[IngestorService] = []
    streams: list[io.StringIO] = []
    stop_events: list[asyncio.Event] = []

    for replica_id in replica_ids:
        config = IngestorConfig(
            database_url="postgresql://dsm_user:dsm_password@localhost:5432/dsm_conecta",
            mqtt_host="broker",
            mqtt_port=1883,
            mqtt_topic=SHARED_TOPIC,
            mqtt_protocol_version=5,
            mqtt_client_id=replica_id,
            batch_size=5,
            batch_flush_interval_seconds=0.02,
            queue_max_size=100,
        )
        logger, stream = _make_json_logger(f"test.conc.replica.{replica_id}")
        streams.append(stream)
        stop_events.append(asyncio.Event())

        def _make_factory(rid: str):
            def _factory(**kwargs):
                broker.client_kwargs_by_replica[rid] = kwargs
                return _SimulatedMqtt5Client(broker=broker, replica_id=rid)

            return _factory

        services.append(
            IngestorService(
                config=config,
                repository=shared_db,
                client_factory=_make_factory(replica_id),
                logger=logger,
            )
        )

    tasks = [
        asyncio.create_task(svc.run(stop_event=stop_evt))
        for svc, stop_evt in zip(services, stop_events, strict=True)
    ]

    try:
        await asyncio.wait_for(broker.all_subscribed.wait(), timeout=2.0)

        unique_events = [
            (str(uuid.uuid4()), f"2026-11-21T18:00:{i:02d}Z", f"2026-11-21T15:00:{i:02d}-03:00")
            for i in range(20)
        ]
        for eid, utc_ts, _ in unique_events:
            broker.publish("dsm/prod/app/interacao/tela", _make_payload_bytes(eid, timestamp=utc_ts))
        for eid, utc_ts, _ in unique_events:
            broker.publish("dsm/prod/app/interacao/tela", _make_payload_bytes(eid, timestamp=utc_ts))
        for eid, _, offset_ts in unique_events:
            broker.publish(
                "dsm/prod/app/interacao/tela", _make_payload_bytes(eid, timestamp=offset_ts)
            )

        deadline = asyncio.get_running_loop().time() + 5.0
        while asyncio.get_running_loop().time() < deadline:
            all_logs = [entry for stream in streams for entry in _parse_json_logs(stream)]
            processed = [
                entry
                for entry in all_logs
                if entry["event"] in ("event_persisted", "event_duplicate_ignored")
            ]
            if len(processed) == 60:
                break
            await asyncio.sleep(0.02)
    finally:
        for stop_evt in stop_events:
            stop_evt.set()
        await asyncio.wait_for(asyncio.gather(*tasks), timeout=2.0)

    for replica_id in replica_ids:
        assert broker.client_kwargs_by_replica[replica_id]["protocol"] == aiomqtt.ProtocolVersion.V5
        assert broker.subscribed_topics_by_replica[replica_id] == [SHARED_TOPIC]

    active_replicas = sum(1 for count in broker.delivery_counts.values() if count > 0)
    assert active_replicas >= 2
    assert sum(broker.delivery_counts.values()) == 60

    assert len(shared_db.rows) == 20

    all_logs = [entry for stream in streams for entry in _parse_json_logs(stream)]
    persisted_logs = [entry for entry in all_logs if entry["event"] == "event_persisted"]
    dup_logs = [entry for entry in all_logs if entry["event"] == "event_duplicate_ignored"]

    assert len(persisted_logs) == 20
    assert len(dup_logs) == 40
    for entry in dup_logs:
        assert entry["event"] == "event_duplicate_ignored"
        assert entry["event_id"]
        assert entry["timestamp"]
        assert entry["source"] == "app_mobile"


def test_mosquitto_acl_allows_ingestor_shared_subscription_and_preserves_gateway():
    acl_path = Path(__file__).resolve().parents[3] / "deployments" / "docker" / "mosquitto.acl"
    content = acl_path.read_text(encoding="utf-8")

    users: dict[str, list[str]] = {}
    current_user: str | None = None
    for raw_line in content.splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("user "):
            current_user = line.split(maxsplit=1)[1]
            users.setdefault(current_user, [])
        elif current_user is not None:
            users[current_user].append(line)

    assert "topic read dsm/prod/#" in users["ingestor_user"]
    assert "topic read $share/ingestors/dsm/prod/#" in users["ingestor_user"]
    assert "topic read dsm/prod/#" in users["gateway_user"]


async def test_processor_persist_batch_handles_empty_cache_hits_and_db_errors():
    repo = AsyncMock()
    repo.insert_events_batch = AsyncMock(
        side_effect=[
            TimeoutError("batch timeout"),
            [True, False],
        ]
    )
    logger, stream = _make_json_logger("test.conc.persist_batch_edges")
    cache = SlidingWindowDeduplicationCache(max_size=100, ttl_seconds=60.0)
    processor = MessageProcessor(repository=repo, logger=logger, dedup_cache=cache)

    assert await processor.persist_batch([]) == []
    repo.insert_events_batch.assert_not_awaited()

    ev1 = _make_event()
    ev2 = _make_event()
    topic = "dsm/prod/app/interacao/tela"

    failed = await processor.persist_batch([(topic, ev1), (topic, ev2)])
    assert failed == [
        ProcessingStatus.PERSISTENCE_ERROR,
        ProcessingStatus.PERSISTENCE_ERROR,
    ]
    assert len(cache) == 0

    recovered = await processor.persist_batch([(topic, ev1), (topic, ev2)])
    assert recovered == [
        ProcessingStatus.PERSISTED,
        ProcessingStatus.DUPLICATE_IGNORED,
    ]
    assert repo.insert_events_batch.await_count == 2

    all_cached = await processor.persist_batch([(topic, ev1), (topic, ev2)])
    assert all_cached == [
        ProcessingStatus.DUPLICATE_IGNORED,
        ProcessingStatus.DUPLICATE_IGNORED,
    ]
    assert repo.insert_events_batch.await_count == 2

    logs = _parse_json_logs(stream)
    failed_logs = [entry for entry in logs if entry["event"] == "persistence_failed"]
    assert len(failed_logs) == 2
    assert all(entry["batch_size"] == 2 for entry in failed_logs)
    cache_dup_logs = [
        entry
        for entry in logs
        if entry["event"] == "event_duplicate_ignored"
        and entry.get("dedup_layer") == "cache"
    ]
    assert len(cache_dup_logs) == 2


async def test_processor_persist_batch_fallback_deduplicates_intra_batch():
    repo = AsyncMock()
    repo.insert_event = AsyncMock(return_value=True)
    logger, stream = _make_json_logger("test.conc.persist_batch_fallback")
    cache = SlidingWindowDeduplicationCache(max_size=100, ttl_seconds=60.0)
    processor = MessageProcessor(repository=repo, logger=logger, dedup_cache=cache)

    ev = _make_event()
    topic = "dsm/prod/app/interacao/tela"

    statuses = await processor.persist_batch([(topic, ev), (topic, ev)])
    assert statuses == [
        ProcessingStatus.PERSISTED,
        ProcessingStatus.DUPLICATE_IGNORED,
    ]
    repo.insert_event.assert_awaited_once()
    logs = _parse_json_logs(stream)
    assert logs[1]["event"] == "event_duplicate_ignored"
    assert logs[1]["dedup_layer"] == "cache"


async def test_processor_persist_batch_deduplicates_intra_batch_burst_before_db():
    repo = AsyncMock()
    repo.insert_events_batch = AsyncMock(
        side_effect=[
            TimeoutError("batch timeout"),
            [True],
        ]
    )
    logger, stream = _make_json_logger("test.conc.intra_batch_dedup")
    cache = SlidingWindowDeduplicationCache(max_size=100, ttl_seconds=60.0)
    processor = MessageProcessor(repository=repo, logger=logger, dedup_cache=cache)

    shared_id = str(uuid.uuid4())
    ev_utc = _make_event(shared_id, timestamp=datetime(2026, 11, 21, 18, 0, 0, tzinfo=UTC))
    ev_offset = _make_event(
        shared_id,
        timestamp=datetime(2026, 11, 21, 15, 0, 0, tzinfo=timezone(timedelta(hours=-3))),
    )
    topic = "dsm/prod/app/interacao/tela"
    burst = [(topic, ev_utc), (topic, ev_utc), (topic, ev_offset)]

    failed = await processor.persist_batch(burst)
    assert failed == [
        ProcessingStatus.PERSISTENCE_ERROR,
        ProcessingStatus.PERSISTENCE_ERROR,
        ProcessingStatus.PERSISTENCE_ERROR,
    ]
    assert len(repo.insert_events_batch.await_args_list[0].args[0]) == 1
    assert len(cache) == 0

    succeeded = await processor.persist_batch(burst)
    assert succeeded == [
        ProcessingStatus.PERSISTED,
        ProcessingStatus.DUPLICATE_IGNORED,
        ProcessingStatus.DUPLICATE_IGNORED,
    ]
    assert len(repo.insert_events_batch.await_args_list[1].args[0]) == 1
    assert len(cache) == 1

    logs = _parse_json_logs(stream)
    persisted_logs = [entry for entry in logs if entry["event"] == "event_persisted"]
    dup_logs = [entry for entry in logs if entry["event"] == "event_duplicate_ignored"]
    assert len(persisted_logs) == 1
    assert len(dup_logs) == 2
    assert all(entry["dedup_layer"] == "cache" for entry in dup_logs)


async def test_processor_persist_batch_handles_mismatched_result_length_safely():
    repo = AsyncMock()
    repo.insert_events_batch = AsyncMock(return_value=[True])
    logger, stream = _make_json_logger("test.conc.batch_len_mismatch")
    cache = SlidingWindowDeduplicationCache(max_size=100, ttl_seconds=60.0)
    processor = MessageProcessor(repository=repo, logger=logger, dedup_cache=cache)

    ev1 = _make_event()
    ev2 = _make_event()
    topic = "dsm/prod/app/interacao/tela"

    statuses = await processor.persist_batch([(topic, ev1), (topic, ev2)])

    assert statuses == [
        ProcessingStatus.PERSISTENCE_ERROR,
        ProcessingStatus.PERSISTENCE_ERROR,
    ]
    assert len(cache) == 0
    logs = _parse_json_logs(stream)
    failed_logs = [entry for entry in logs if entry["event"] == "persistence_failed"]
    assert len(failed_logs) == 2
    assert all(entry["error_type"] == "ValueError" for entry in failed_logs)


async def test_service_aborts_cleanly_without_deadlock_if_writer_fails_while_queue_full():
    class _CrashingBatchRepository:
        def __init__(self) -> None:
            self.closed = False
            self._first = True
            self.block_first = asyncio.Event()

        async def connect(self) -> None:
            return None

        async def close(self) -> None:
            self.closed = True

        async def insert_event(self, event: TelemetryEvent) -> bool:
            return True

        async def insert_events_batch(self, events: list[TelemetryEvent]) -> list[bool]:
            if self._first:
                self._first = False
                await self.block_first.wait()
            raise AssertionError("fatal writer bug")

    config = IngestorConfig(
        database_url="postgresql://dsm_user:dsm_password@localhost:5432/dsm_conecta",
        mqtt_host="broker",
        mqtt_port=1883,
        mqtt_topic=SHARED_TOPIC,
        queue_max_size=2,
        batch_size=1,
        batch_flush_interval_seconds=0.05,
    )
    repo = _CrashingBatchRepository()
    logger, stream = _make_json_logger("test.conc.writer_crash_full_queue")
    messages = [
        SimpleNamespace(
            topic="dsm/prod/app/interacao/tela",
            payload=_make_payload_bytes(str(uuid.uuid4())),
        )
        for _ in range(10)
    ]
    fake_client = _FakeStreamMqttClient(messages=messages, hold_open=True)

    service = IngestorService(
        config=config,
        repository=repo,
        client_factory=lambda **_: fake_client,
        logger=logger,
    )

    task = asyncio.create_task(service.run())
    deadline = asyncio.get_running_loop().time() + 1.0
    backpressure_seen = False
    while asyncio.get_running_loop().time() < deadline:
        if any(
            entry["event"] == "backpressure_queue_full"
            for entry in _parse_json_logs(stream)
        ):
            backpressure_seen = True
            break
        await asyncio.sleep(0.01)

    assert backpressure_seen is True

    started_abort = asyncio.get_running_loop().time()
    repo.block_first.set()

    with pytest.raises(AssertionError, match="fatal writer bug"):
        await asyncio.wait_for(task, timeout=0.5)

    assert asyncio.get_running_loop().time() - started_abort < 0.3
    assert repo.closed is True
    assert fake_client.exited is True
    assert service.is_running is False
