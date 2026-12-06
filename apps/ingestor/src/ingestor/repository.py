import asyncio
import json
from collections.abc import Awaitable, Callable, Sequence
from datetime import UTC, datetime
from typing import Any, Protocol
from uuid import UUID

import asyncpg
from schemas import TelemetryEvent

INSERT_TELEMETRY_EVENT_SQL = """
INSERT INTO telemetry_events (event_id, timestamp, session_id, source, category, payload)
VALUES ($1, $2, $3, $4, $5, $6::jsonb)
ON CONFLICT (event_id, timestamp) DO NOTHING
""".strip()

INSERT_TELEMETRY_EVENTS_BATCH_SQL = """
INSERT INTO telemetry_events (event_id, timestamp, session_id, source, category, payload)
SELECT * FROM UNNEST(
    $1::uuid[],
    $2::timestamptz[],
    $3::uuid[],
    $4::text[],
    $5::text[],
    $6::jsonb[]
)
ON CONFLICT (event_id, timestamp) DO NOTHING
RETURNING event_id, timestamp
""".strip()


class EventRepository(Protocol):
    async def connect(self) -> None: ...

    async def close(self) -> None: ...

    async def insert_event(self, event: TelemetryEvent) -> bool: ...

    async def insert_events_batch(
        self, events: Sequence[TelemetryEvent]
    ) -> list[bool]: ...


class TelemetryRepository:
    def __init__(
        self,
        dsn: str,
        min_size: int = 1,
        max_size: int = 5,
        command_timeout: float = 10.0,
        close_timeout: float = 5.0,
        pool_factory: Callable[..., Awaitable[Any]] = asyncpg.create_pool,
    ) -> None:
        self._dsn = dsn
        self._min_size = min_size
        self._max_size = max_size
        self._command_timeout = command_timeout
        self._close_timeout = close_timeout
        self._pool_factory = pool_factory
        self._pool: Any = None

    @property
    def is_connected(self) -> bool:
        return self._pool is not None

    async def connect(self) -> None:
        if self._pool is not None:
            return
        self._pool = await self._pool_factory(
            dsn=self._dsn,
            min_size=self._min_size,
            max_size=self._max_size,
            command_timeout=self._command_timeout,
        )

    async def close(self) -> None:
        if self._pool is None:
            return
        pool = self._pool
        self._pool = None
        try:
            await asyncio.wait_for(pool.close(), timeout=self._close_timeout)
        except TimeoutError:
            terminate = getattr(pool, "terminate", None)
            if callable(terminate):
                terminate()

    async def insert_event(self, event: TelemetryEvent) -> bool:
        if self._pool is None:
            raise RuntimeError("Pool de conexões TimescaleDB não foi inicializado.")

        serialized_payload = json.dumps(
            event.payload,
            ensure_ascii=False,
            allow_nan=False,
        )
        async with self._pool.acquire() as conn:
            status = await conn.execute(
                INSERT_TELEMETRY_EVENT_SQL,
                UUID(event.event_id),
                event.timestamp,
                UUID(event.session_id),
                event.source.value,
                event.category.value,
                serialized_payload,
            )
        return status != "INSERT 0 0"

    async def insert_events_batch(self, events: Sequence[TelemetryEvent]) -> list[bool]:
        if not events:
            return []
        if self._pool is None:
            raise RuntimeError("Pool de conexões TimescaleDB não foi inicializado.")

        event_ids: list[UUID] = []
        timestamps: list[datetime] = []
        session_ids: list[UUID] = []
        sources: list[str] = []
        categories: list[str] = []
        payloads: list[str] = []
        event_keys: list[tuple[str, datetime]] = []

        for event in events:
            event_uuid = UUID(event.event_id)
            payloads.append(
                json.dumps(
                    event.payload,
                    ensure_ascii=False,
                    allow_nan=False,
                )
            )
            event_ids.append(event_uuid)
            timestamps.append(event.timestamp)
            session_ids.append(UUID(event.session_id))
            sources.append(event.source.value)
            categories.append(event.category.value)
            event_keys.append((str(event_uuid), event.timestamp.astimezone(UTC)))

        async with self._pool.acquire() as conn:
            rows = await conn.fetch(
                INSERT_TELEMETRY_EVENTS_BATCH_SQL,
                event_ids,
                timestamps,
                session_ids,
                sources,
                categories,
                payloads,
            )

        inserted_keys = {
            (str(row["event_id"]), row["timestamp"].astimezone(UTC)) for row in rows
        }
        results: list[bool] = []
        for key in event_keys:
            if key in inserted_keys:
                inserted_keys.remove(key)
                results.append(True)
            else:
                results.append(False)
        return results
