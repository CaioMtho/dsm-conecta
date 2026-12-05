import asyncio
import json
import uuid
from contextlib import asynccontextmanager
from datetime import UTC, datetime
from unittest.mock import AsyncMock, MagicMock
from uuid import UUID

import asyncpg
import pytest
from ingestor.repository import INSERT_TELEMETRY_EVENT_SQL, TelemetryRepository
from schemas import EventCategory, EventSource, TelemetryEvent

VALID_EVENT_ID = "550e8400-e29b-41d4-a716-446655440000"
VALID_SESSION_ID = "6ba7b810-9dad-11d1-80b4-00c04fd430c8"


class _FakePool:
    def __init__(self, execute_return: str = "INSERT 0 1") -> None:
        self.connection = AsyncMock()
        self.connection.execute.return_value = execute_return
        self.close = AsyncMock()
        self.terminate = MagicMock()

    @asynccontextmanager
    async def acquire(self):
        yield self.connection


def _sample_event(payload: dict | None = None) -> TelemetryEvent:
    return TelemetryEvent(
        schema_version="1.0",
        timestamp=datetime(2026, 11, 21, 18, 0, 0, tzinfo=UTC),
        event_id=VALID_EVENT_ID,
        session_id=VALID_SESSION_ID,
        source=EventSource.APP_MOBILE,
        category=EventCategory.INTERACAO_TELA,
        payload=payload if payload is not None else {"screen_name": "cursos", "duration_seconds": 4.2},
    )


async def test_repository_connects_pool_and_inserts_event():
    fake_pool = _FakePool(execute_return="INSERT 0 1")
    pool_factory = AsyncMock(return_value=fake_pool)

    repo = TelemetryRepository(
        dsn="postgresql://dsm_user:dsm_password@db:5432/dsm_conecta",
        min_size=1,
        max_size=5,
        command_timeout=12.0,
        pool_factory=pool_factory,
    )

    await repo.connect()
    pool_factory.assert_awaited_once_with(
        dsn="postgresql://dsm_user:dsm_password@db:5432/dsm_conecta",
        min_size=1,
        max_size=5,
        command_timeout=12.0,
    )

    inserted = await repo.insert_event(_sample_event())

    assert inserted is True
    fake_pool.connection.execute.assert_awaited_once()
    sql, *params = fake_pool.connection.execute.await_args.args
    assert sql == INSERT_TELEMETRY_EVENT_SQL
    assert "INSERT INTO telemetry_events" in sql
    assert "ON CONFLICT (event_id, timestamp) DO NOTHING" in sql
    assert params == [
        UUID(VALID_EVENT_ID),
        datetime(2026, 11, 21, 18, 0, 0, tzinfo=UTC),
        UUID(VALID_SESSION_ID),
        "app_mobile",
        "interacao_tela",
        json.dumps({"screen_name": "cursos", "duration_seconds": 4.2}, ensure_ascii=False),
    ]

    await repo.close()
    fake_pool.close.assert_awaited_once()


async def test_repository_returns_false_when_duplicate_ignored():
    fake_pool = _FakePool(execute_return="INSERT 0 0")
    repo = TelemetryRepository(
        dsn="postgresql://u:p@localhost:5432/db",
        pool_factory=AsyncMock(return_value=fake_pool),
    )
    await repo.connect()

    inserted = await repo.insert_event(_sample_event())
    assert inserted is False


async def test_repository_rejects_nan_in_payload():
    fake_pool = _FakePool()
    repo = TelemetryRepository(
        dsn="postgresql://u:p@localhost:5432/db",
        pool_factory=AsyncMock(return_value=fake_pool),
    )
    await repo.connect()

    with pytest.raises(ValueError, match="NaN|Out of range"):
        await repo.insert_event(_sample_event(payload={"metric": float("nan")}))


async def test_repository_insert_before_connect_raises():
    repo = TelemetryRepository(dsn="postgresql://u:p@localhost:5432/db")

    with pytest.raises(RuntimeError, match="Pool"):
        await repo.insert_event(_sample_event())


async def test_repository_connect_and_close_are_idempotent():
    fake_pool = _FakePool()
    pool_factory = AsyncMock(return_value=fake_pool)
    repo = TelemetryRepository(
        dsn="postgresql://u:p@localhost:5432/db",
        pool_factory=pool_factory,
    )

    await repo.connect()
    await repo.connect()
    pool_factory.assert_awaited_once()

    await repo.close()
    await repo.close()
    fake_pool.close.assert_awaited_once()


async def test_repository_close_terminates_pool_on_timeout():
    fake_pool = _FakePool()

    async def _hang_forever():
        await asyncio.Future()

    fake_pool.close = AsyncMock(side_effect=_hang_forever)
    repo = TelemetryRepository(
        dsn="postgresql://u:p@localhost:5432/db",
        close_timeout=0.02,
        pool_factory=AsyncMock(return_value=fake_pool),
    )

    await repo.connect()
    await repo.close()

    fake_pool.terminate.assert_called_once()
    assert repo.is_connected is False


async def test_repository_connect_failure_stays_disconnected_and_allows_retry():
    fake_pool = _FakePool(execute_return="INSERT 0 1")
    pool_factory = AsyncMock(side_effect=[TimeoutError("connect timeout"), fake_pool])
    repo = TelemetryRepository(
        dsn="postgresql://u:p@localhost:5432/db",
        pool_factory=pool_factory,
    )

    with pytest.raises(TimeoutError, match="connect timeout"):
        await repo.connect()
    assert repo.is_connected is False

    await repo.connect()
    assert repo.is_connected is True
    assert await repo.insert_event(_sample_event()) is True


async def test_repository_propagates_transient_db_errors_and_recovers_on_same_pool():
    fake_pool = _FakePool()
    fake_pool.connection.execute = AsyncMock(
        side_effect=[
            TimeoutError("query timed out"),
            asyncpg.ConnectionDoesNotExistError("backend terminated"),
            "INSERT 0 1",
        ]
    )
    repo = TelemetryRepository(
        dsn="postgresql://u:p@localhost:5432/db",
        pool_factory=AsyncMock(return_value=fake_pool),
    )
    await repo.connect()

    with pytest.raises(TimeoutError):
        await repo.insert_event(_sample_event())

    with pytest.raises(asyncpg.ConnectionDoesNotExistError):
        await repo.insert_event(_sample_event())

    assert repo.is_connected is True
    assert await repo.insert_event(_sample_event()) is True


async def test_repository_handles_concurrent_inserts_with_conflict_detection():
    seen: set[tuple[UUID, datetime]] = set()
    fake_pool = _FakePool()

    async def _execute(_sql, event_id, timestamp, *_rest):
        await asyncio.sleep(0.005)
        key = (event_id, timestamp)
        if key in seen:
            return "INSERT 0 0"
        seen.add(key)
        return "INSERT 0 1"

    fake_pool.connection.execute = AsyncMock(side_effect=_execute)
    repo = TelemetryRepository(
        dsn="postgresql://u:p@localhost:5432/db",
        pool_factory=AsyncMock(return_value=fake_pool),
    )
    await repo.connect()

    unique_ids = [str(uuid.uuid4()) for _ in range(5)]
    events = [
        TelemetryEvent(
            schema_version="1.0",
            timestamp=datetime(2026, 11, 21, 18, 0, 0, tzinfo=UTC),
            event_id=eid,
            session_id=VALID_SESSION_ID,
            source=EventSource.APP_MOBILE,
            category=EventCategory.INTERACAO_TELA,
            payload={"screen_name": "cursos"},
        )
        for eid in [*unique_ids, *unique_ids]
    ]

    results = await asyncio.gather(*(repo.insert_event(event) for event in events))

    assert results.count(True) == len(unique_ids)
    assert results.count(False) == len(unique_ids)
    assert len(seen) == len(unique_ids)
