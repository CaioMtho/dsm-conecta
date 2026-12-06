from __future__ import annotations

import asyncio
import logging
import math
import time
from collections.abc import Callable
from contextlib import suppress
from dataclasses import dataclass, field
from datetime import UTC, datetime
from typing import Any, Protocol

from schemas import TelemetryEvent

from gateway.analytics.engine import DEFAULT_TOP_LIMIT, RealtimeAnalyticsEngine
from gateway.analytics.models import (
    AnomalyAlert,
    QuizProfileMetric,
    RealtimeSnapshot,
)
from gateway.schemas.metrics import PublicRealtimeSnapshot

logger = logging.getLogger("gateway.ws.manager")

MIN_PUBLIC_GROUP_SIZE = 10


class WebSocketSender(Protocol):
    async def send_json(self, data: Any) -> None: ...


def _default_clock() -> datetime:
    return datetime.now(UTC)


def build_public_snapshot(snapshot: RealtimeSnapshot) -> PublicRealtimeSnapshot:
    suppressed = snapshot.active_visitors < MIN_PUBLIC_GROUP_SIZE
    visible_quiz_counts = {
        profile: metric.count
        for profile, metric in snapshot.quiz_distribution.items()
        if metric.count >= MIN_PUBLIC_GROUP_SIZE
    }
    visible_quiz_total = sum(visible_quiz_counts.values())
    quiz_distribution = {
        profile: QuizProfileMetric(
            count=count,
            percentage=round((count / visible_quiz_total) * 100.0, 2),
        )
        for profile, count in visible_quiz_counts.items()
    }

    return PublicRealtimeSnapshot(
        window=snapshot.window,
        generated_at=snapshot.generated_at,
        active_visitors=None if suppressed else snapshot.active_visitors,
        suppressed_below_threshold=suppressed,
        total_events=(
            snapshot.total_events
            if snapshot.total_events >= MIN_PUBLIC_GROUP_SIZE
            else None
        ),
        stand_visitor_count=(
            snapshot.stand_visitor_count
            if snapshot.stand_visitor_count >= MIN_PUBLIC_GROUP_SIZE
            else None
        ),
        event_checkins={
            event_id: count
            for event_id, count in snapshot.event_checkins.items()
            if count >= MIN_PUBLIC_GROUP_SIZE
        },
        top_contents=[
            item
            for item in snapshot.top_contents
            if item.access_count >= MIN_PUBLIC_GROUP_SIZE
        ],
        quiz_distribution=quiz_distribution,
    )


@dataclass(eq=False)
class WebSocketClient:
    websocket: WebSocketSender
    window: str
    is_public: bool
    top_limit: int = DEFAULT_TOP_LIMIT
    send_lock: asyncio.Lock = field(default_factory=asyncio.Lock)
    last_update_sent: float = -math.inf
    in_flight: bool = False
    dirty: bool = False
    flush_task: asyncio.Task[None] | None = None


class MetricsWebSocketManager:
    def __init__(
        self,
        *,
        engine: RealtimeAnalyticsEngine,
        coalesce_interval_seconds: float = 0.25,
        heartbeat_interval_seconds: float = 30.0,
        send_timeout_seconds: float = 2.0,
        clock: Callable[[], datetime] = _default_clock,
    ) -> None:
        self._engine = engine
        self._coalesce_interval_seconds = coalesce_interval_seconds
        self._heartbeat_interval_seconds = heartbeat_interval_seconds
        self._send_timeout_seconds = send_timeout_seconds
        self._clock = clock
        self._connections: set[WebSocketClient] = set()
        self._heartbeat_task: asyncio.Task[None] | None = None
        self._stopped = False

    @property
    def active_connections_count(self) -> int:
        return len(self._connections)

    async def start(self) -> None:
        self._stopped = False
        if self._heartbeat_task is None or self._heartbeat_task.done():
            self._heartbeat_task = asyncio.create_task(
                self._heartbeat_loop(),
                name="gateway-ws-heartbeat",
            )

    async def stop(self) -> None:
        self._stopped = True
        if self._heartbeat_task is not None:
            self._heartbeat_task.cancel()
            with suppress(asyncio.CancelledError):
                await self._heartbeat_task
            self._heartbeat_task = None

        for client in list(self._connections):
            await self.disconnect(client)

    async def connect(
        self,
        websocket: WebSocketSender,
        *,
        window: str,
        is_public: bool,
        top_limit: int = DEFAULT_TOP_LIMIT,
    ) -> WebSocketClient:
        if not self._stopped and (
            self._heartbeat_task is None or self._heartbeat_task.done()
        ):
            await self.start()

        client = WebSocketClient(
            websocket=websocket,
            window=window,
            is_public=is_public,
            top_limit=top_limit,
        )
        self._connections.add(client)

        payload = self._build_snapshot_frame(
            frame_type="snapshot",
            client=client,
        )
        sent = await self._send_json_safe(client, payload)
        if not sent:
            await self.disconnect(client)
        return client

    async def disconnect(self, client: WebSocketClient) -> None:
        self._connections.discard(client)
        current_task = asyncio.current_task()
        if client.flush_task is not None and client.flush_task is not current_task:
            client.flush_task.cancel()
            with suppress(asyncio.CancelledError):
                await client.flush_task
        client.flush_task = None
        client.dirty = False

    async def on_analytics_event(
        self,
        _event: TelemetryEvent,
        alert: AnomalyAlert | None,
    ) -> None:
        if not self._connections:
            return

        if alert is not None:
            alert_frame = {
                "type": "anomaly_alert",
                "generated_at": self._now_iso(),
                "alert": alert.model_dump(mode="json"),
            }
            await asyncio.gather(
                *(
                    self._send_json_safe(client, alert_frame)
                    for client in list(self._connections)
                    if not client.is_public
                ),
                return_exceptions=True,
            )

        frame_cache: dict[tuple[str, str, int, bool], dict[str, Any]] = {}
        await asyncio.gather(
            *(
                self._schedule_update(client, frame_cache=frame_cache)
                for client in list(self._connections)
            ),
            return_exceptions=True,
        )

    async def _schedule_update(
        self,
        client: WebSocketClient,
        *,
        frame_cache: dict[tuple[str, str, int, bool], dict[str, Any]] | None = None,
    ) -> None:
        if client not in self._connections:
            return

        now_mono = time.monotonic()
        elapsed = now_mono - client.last_update_sent

        if (
            elapsed >= self._coalesce_interval_seconds
            and not client.in_flight
            and (client.flush_task is None or client.flush_task.done())
        ):
            client.dirty = False
            client.in_flight = True
            client.last_update_sent = now_mono
            try:
                await self._send_metrics_update(client, frame_cache=frame_cache)
            finally:
                client.in_flight = False
            return

        client.dirty = True
        if client.flush_task is None or client.flush_task.done():
            delay = max(0.0, self._coalesce_interval_seconds - elapsed)
            client.flush_task = asyncio.create_task(
                self._delayed_flush(client, delay),
                name="gateway-ws-coalesce-flush",
            )

    async def _delayed_flush(self, client: WebSocketClient, delay: float) -> None:
        try:
            await asyncio.sleep(delay)
            if client not in self._connections:
                return
            if client.dirty:
                client.dirty = False
                client.in_flight = True
                client.last_update_sent = time.monotonic()
                try:
                    await self._send_metrics_update(client)
                finally:
                    client.in_flight = False
        finally:
            if client.flush_task is asyncio.current_task():
                client.flush_task = None
            if (
                client.dirty
                and client in self._connections
                and not self._stopped
            ):
                client.flush_task = asyncio.create_task(
                    self._delayed_flush(client, self._coalesce_interval_seconds),
                    name="gateway-ws-coalesce-flush",
                )

    async def _send_metrics_update(
        self,
        client: WebSocketClient,
        *,
        frame_cache: dict[tuple[str, str, int, bool], dict[str, Any]] | None = None,
    ) -> bool:
        payload = self._build_snapshot_frame(
            frame_type="metrics_update",
            client=client,
            frame_cache=frame_cache,
        )
        return await self._send_json_safe(client, payload)

    def _build_snapshot_frame(
        self,
        *,
        frame_type: str,
        client: WebSocketClient,
        frame_cache: dict[tuple[str, str, int, bool], dict[str, Any]] | None = None,
    ) -> dict[str, Any]:
        cache_key = (frame_type, client.window, client.top_limit, client.is_public)
        if frame_cache is not None and cache_key in frame_cache:
            return frame_cache[cache_key]

        snapshot = self._engine.get_snapshot(
            client.window,
            top_limit=client.top_limit,
        )
        data = (
            build_public_snapshot(snapshot).model_dump(mode="json")
            if client.is_public
            else snapshot.model_dump(mode="json")
        )
        frame = {
            "type": frame_type,
            "window": client.window,
            "generated_at": snapshot.generated_at.isoformat(),
            "data": data,
        }
        if frame_cache is not None:
            frame_cache[cache_key] = frame
        return frame

    def _now_iso(self) -> str:
        now = self._clock()
        if now.tzinfo is None or now.utcoffset() is None:
            now = now.replace(tzinfo=UTC)
        return now.astimezone(UTC).isoformat()

    async def _send_json_safe(
        self,
        client: WebSocketClient,
        payload: dict[str, Any],
    ) -> bool:
        if client not in self._connections:
            return False
        try:
            async with client.send_lock:
                if client not in self._connections:
                    return False
                await asyncio.wait_for(
                    client.websocket.send_json(payload),
                    timeout=self._send_timeout_seconds,
                )
            return True
        except Exception:
            logger.debug("Removendo conexão WebSocket após falha no envio.", exc_info=True)
            await self.disconnect(client)
            return False

    async def _heartbeat_loop(self) -> None:
        while not self._stopped:
            await asyncio.sleep(self._heartbeat_interval_seconds)
            if not self._connections:
                continue
            frame = {
                "type": "heartbeat",
                "generated_at": self._now_iso(),
            }
            await asyncio.gather(
                *(
                    self._send_json_safe(client, frame)
                    for client in list(self._connections)
                ),
                return_exceptions=True,
            )
