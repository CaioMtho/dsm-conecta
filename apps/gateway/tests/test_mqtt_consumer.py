from __future__ import annotations

import asyncio
import json
import logging
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from typing import Self
from uuid import uuid4

import aiomqtt
import pytest
from gateway.analytics.engine import RealtimeAnalyticsEngine
from gateway.analytics.mqtt_consumer import MqttAnalyticsConsumer
from gateway.config import GatewaySettings
from gateway.main import create_app
from schemas import EventCategory, EventSource, TelemetryEvent


@dataclass
class FakeMqttMessage:
    topic: str
    payload: bytes | str


class FakeMqttClient:
    def __init__(
        self,
        *,
        messages: list[FakeMqttMessage] | None = None,
        fail_on_enter: Exception | None = None,
        suback_result: object = 1,
        hold_open: asyncio.Event | None = None,
    ) -> None:
        self._messages = list(messages or [])
        self._fail_on_enter = fail_on_enter
        self._suback_result = suback_result
        self._hold_open = hold_open
        self.subscriptions: list[tuple[str, int]] = []
        self.entered = False
        self.exited = False

    async def __aenter__(self) -> Self:
        if self._fail_on_enter is not None:
            raise self._fail_on_enter
        self.entered = True
        return self

    async def __aexit__(self, exc_type, exc, tb) -> None:
        self.exited = True

    async def subscribe(self, topic: str, qos: int = 0) -> object:
        self.subscriptions.append((topic, qos))
        return self._suback_result

    @property
    def messages(self):
        async def _gen():
            for msg in self._messages:
                yield msg
            if self._hold_open is not None:
                await self._hold_open.wait()

        return _gen()


def _valid_event_json(
    *,
    now: datetime,
    event_id: str | None = None,
    session_id: str | None = None,
    category: EventCategory = EventCategory.INTERACAO_TELA,
    payload: dict | None = None,
) -> bytes:
    event = TelemetryEvent(
        schema_version="1.0",
        timestamp=now,
        event_id=event_id or str(uuid4()),
        session_id=session_id or str(uuid4()),
        source=EventSource.APP_MOBILE,
        category=category,
        payload=payload if payload is not None else {"screen_name": "/home"},
    )
    return event.model_dump_json().encode("utf-8")


async def test_consumer_ingests_valid_ignores_status_dedups_and_notifies_listeners(
    caplog: pytest.LogCaptureFixture,
):
    now = datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)
    engine = RealtimeAnalyticsEngine(clock=lambda: now)
    duplicate_id = str(uuid4())

    messages = [
        FakeMqttMessage("dsm/prod/totem/sensor/status", b'{"status": "online"}'),
        FakeMqttMessage("dsm/prod/app/interacao/tela", b"{not-json"),
        FakeMqttMessage(
            "dsm/prod/app/interacao/tela",
            json.dumps({"schema_version": "1.0", "event_id": "invalid"}).encode(),
        ),
        FakeMqttMessage(
            "dsm/prod/app/interacao/tela",
            _valid_event_json(now=now, event_id=duplicate_id),
        ),
        FakeMqttMessage(
            "dsm/prod/app/interacao/tela",
            _valid_event_json(now=now, event_id=duplicate_id),
        ),
        FakeMqttMessage(
            "dsm/prod/app/interacao/tela",
            _valid_event_json(now=now, payload={"screen_name": "/projects"}),
        ),
    ]

    stop_event = asyncio.Event()
    captured_kwargs: list[dict] = []
    client_instance = FakeMqttClient(messages=messages, hold_open=stop_event)
    statuses: list[str] = []

    def client_factory(**kwargs):
        captured_kwargs.append(kwargs)
        return client_instance

    sync_received: list[tuple[TelemetryEvent, object]] = []
    async_received: list[tuple[TelemetryEvent, object]] = []

    def failing_listener(event, alert):
        raise RuntimeError("falha isolada no listener")

    def sync_listener(event, alert):
        sync_received.append((event, alert))

    async def async_listener(event, alert):
        async_received.append((event, alert))

    consumer = MqttAnalyticsConsumer(
        engine=engine,
        host="broker-test",
        port=1883,
        username="gateway_user",
        password="gateway_password",
        client_factory=client_factory,
        on_status_change=statuses.append,
    )
    consumer.add_listener(failing_listener)
    consumer.add_listener(sync_listener)
    consumer.add_listener(async_listener)

    async def stop_after_messages():
        while len(async_received) < 2:
            await asyncio.sleep(0.01)
        stop_event.set()

    with caplog.at_level(logging.WARNING, logger="gateway.analytics.mqtt_consumer"):
        await asyncio.gather(
            consumer.run(stop_event=stop_event),
            stop_after_messages(),
        )

    assert captured_kwargs[0]["hostname"] == "broker-test"
    assert captured_kwargs[0]["port"] == 1883
    assert captured_kwargs[0]["username"] == "gateway_user"
    assert captured_kwargs[0]["password"] == "gateway_password"
    assert client_instance.subscriptions == [("dsm/prod/#", 1)]
    assert statuses[0] == "up"

    snap = engine.get_snapshot()
    assert snap.total_events == 2
    assert len(sync_received) == 2
    assert len(async_received) == 2

    discarded_logs = [
        json.loads(record.getMessage())
        for record in caplog.records
        if record.levelno == logging.WARNING
    ]
    assert len(discarded_logs) >= 2
    assert all(entry["event"] == "mqtt_message_discarded" for entry in discarded_logs)


async def test_consumer_exponential_backoff_and_reset_on_reconnect():
    now = datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)
    engine = RealtimeAnalyticsEngine(clock=lambda: now)

    delays: list[float] = []
    attempts = 0
    stop_event = asyncio.Event()
    statuses: list[str] = []

    async def fake_wait(ev: asyncio.Event, delay: float) -> None:
        delays.append(delay)
        if len(delays) >= 9:
            ev.set()

    def client_factory(**kwargs):
        nonlocal attempts
        attempts += 1
        # Fail 7 times (1, 2, 4, 8, 16, 30, 30), then succeed once, then fail again (resets to 1)
        if attempts <= 7:
            return FakeMqttClient(fail_on_enter=aiomqtt.MqttError("broker down"))
        if attempts == 8:
            return FakeMqttClient(messages=[])
        return FakeMqttClient(fail_on_enter=aiomqtt.MqttError("broker dropped again"))

    consumer = MqttAnalyticsConsumer(
        engine=engine,
        host="broker",
        port=1883,
        username="gateway_user",
        password="secret",
        client_factory=client_factory,
        wait_fn=fake_wait,
        on_status_change=statuses.append,
    )

    await consumer.run(stop_event=stop_event)

    assert delays[:7] == [1.0, 2.0, 4.0, 8.0, 16.0, 30.0, 30.0]
    assert delays[7] == 1.0
    assert "up" in statuses
    assert "down" in statuses


async def test_consumer_rejects_failed_suback_and_retries():
    now = datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)
    engine = RealtimeAnalyticsEngine(clock=lambda: now)
    delays: list[float] = []
    stop_event = asyncio.Event()

    async def fake_wait(ev: asyncio.Event, delay: float) -> None:
        delays.append(delay)
        ev.set()

    consumer = MqttAnalyticsConsumer(
        engine=engine,
        host="broker",
        port=1883,
        username="gateway_user",
        password="secret",
        client_factory=lambda **kw: FakeMqttClient(suback_result=[128]),
        wait_fn=fake_wait,
    )

    await consumer.run(stop_event=stop_event)
    assert delays == [1.0]


async def test_fastapi_lifespan_starts_and_stops_mqtt_consumer_when_enabled(
    monkeypatch: pytest.MonkeyPatch,
):
    hold_open = asyncio.Event()
    client_instance = FakeMqttClient(messages=[], hold_open=hold_open)

    monkeypatch.setattr(
        "gateway.analytics.mqtt_consumer.aiomqtt.Client",
        lambda **kwargs: client_instance,
    )

    settings = GatewaySettings(
        jwt_secret="test-secret-key-with-at-least-32-characters-long",
        mqtt_enabled=True,
        mqtt_broker_host="broker",
        mqtt_broker_port=1883,
        mqtt_broker_user="gateway_user",
        mqtt_broker_password="gateway_pass_dev",
    )
    app = create_app(settings=settings, init_db=False)

    async with app.router.lifespan_context(app):
        for _ in range(50):
            if app.state.mqtt_status == "up":
                break
            await asyncio.sleep(0.01)
        assert app.state.mqtt_status == "up"
        assert app.state.analytics_engine is not None
        assert app.state.mqtt_consumer is not None

    assert client_instance.entered is True
    assert client_instance.exited is True


async def test_fastapi_lifespan_keeps_mqtt_disabled_when_flag_false():
    settings = GatewaySettings(
        jwt_secret="test-secret-key-with-at-least-32-characters-long",
        mqtt_enabled=False,
    )
    app = create_app(settings=settings, init_db=False)

    async with app.router.lifespan_context(app):
        assert app.state.mqtt_status == "disabled"
        assert app.state.analytics_engine is not None
        assert app.state.mqtt_consumer is not None


async def test_consumer_payload_decoding_alert_forwarding_and_listener_removal(
    caplog: pytest.LogCaptureFixture,
):
    now = datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)
    clock_now = [now]
    engine = RealtimeAnalyticsEngine(
        clock=lambda: clock_now[0],
        anomaly_min_buckets=2,
        anomaly_zero_baseline_min_count=2,
    )
    consumer = MqttAnalyticsConsumer(
        engine=engine,
        host="broker",
        port=1883,
        max_payload_bytes=2048,
    )

    received_alerts: list[object] = []

    def temp_listener(event, alert):
        received_alerts.append(alert)

    consumer.add_listener(temp_listener)
    consumer.remove_listener(temp_listener)
    consumer.remove_listener(temp_listener)
    consumer.add_listener(temp_listener)

    with caplog.at_level(logging.WARNING, logger="gateway.analytics.mqtt_consumer"):
        assert await consumer.handle_message("dsm/prod/app/x", b"\xff\xfe") is False
        assert await consumer.handle_message("dsm/prod/app/x", b"x" * 3000) is False
        assert await consumer.handle_message("dsm/prod/app/x", "x" * 3000) is False

    # String payload works as well as bytes
    first_payload = _valid_event_json(now=clock_now[0]).decode("utf-8")
    assert await consumer.handle_message("dsm/prod/app/interacao/tela", first_payload) is True

    # Advance 5m so baseline is all zeros, then send 2 events to trigger spike_from_zero_baseline
    clock_now[0] = datetime(2026, 11, 22, 18, 5, 0, tzinfo=UTC)
    assert await consumer.handle_message(
        "dsm/prod/app/interacao/tela", _valid_event_json(now=clock_now[0])
    ) is True
    assert await consumer.handle_message(
        "dsm/prod/app/interacao/tela", _valid_event_json(now=clock_now[0])
    ) is True

    alerts_emitted = [a for a in received_alerts if a is not None]
    assert len(alerts_emitted) == 1
    assert alerts_emitted[0].reason == "spike_from_zero_baseline"
    assert consumer.status == "down"


async def test_consumer_clean_disconnect_sets_down_logs_and_applies_exponential_backoff(
    caplog: pytest.LogCaptureFixture,
):
    now = datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)
    engine = RealtimeAnalyticsEngine(clock=lambda: now)
    stop_event = asyncio.Event()
    delays: list[float] = []
    statuses_during_wait: list[str] = []
    attempts = 0

    consumer: MqttAnalyticsConsumer

    async def fake_wait(ev: asyncio.Event, delay: float) -> None:
        delays.append(delay)
        statuses_during_wait.append(consumer.status)
        if len(delays) >= 7:
            ev.set()

    def client_factory(**kwargs):
        nonlocal attempts
        attempts += 1
        if attempts >= 10:
            stop_event.set()
        return FakeMqttClient(messages=[])

    consumer = MqttAnalyticsConsumer(
        engine=engine,
        host="broker",
        port=1883,
        username="gateway_user",
        password="secret",
        client_factory=client_factory,
        wait_fn=fake_wait,
    )

    with caplog.at_level(logging.WARNING, logger="gateway.analytics.mqtt_consumer"):
        await consumer.run(stop_event=stop_event)

    assert delays == [1.0, 2.0, 4.0, 8.0, 16.0, 30.0, 30.0]
    assert statuses_during_wait == ["down"] * 7
    assert consumer.status == "down"

    warning_logs = [
        json.loads(record.getMessage())
        for record in caplog.records
        if record.levelno == logging.WARNING
    ]
    assert len(warning_logs) == 7
    assert [entry["retry_in_seconds"] for entry in warning_logs] == delays


async def test_consumer_run_sets_status_down_on_unexpected_exception():
    now = datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)
    engine = RealtimeAnalyticsEngine(clock=lambda: now)
    statuses: list[str] = []

    class ExplodingMessagesClient(FakeMqttClient):
        @property
        def messages(self):
            async def _gen():
                raise RuntimeError("falha inesperada no iterador")
                yield  # pragma: no cover

            return _gen()

    consumer = MqttAnalyticsConsumer(
        engine=engine,
        host="broker",
        port=1883,
        client_factory=lambda **kw: ExplodingMessagesClient(),
        on_status_change=statuses.append,
    )

    with pytest.raises(RuntimeError, match="falha inesperada no iterador"):
        await consumer.run(stop_event=asyncio.Event())

    assert statuses == ["up", "down"]
    assert consumer.status == "down"


async def test_consumer_logs_debug_for_out_of_window_timestamps_and_stays_silent_for_duplicates(
    caplog: pytest.LogCaptureFixture,
):
    now = datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)
    engine = RealtimeAnalyticsEngine(clock=lambda: now)
    consumer = MqttAnalyticsConsumer(
        engine=engine,
        host="broker",
        port=1883,
    )

    dup_id = str(uuid4())
    old_id = str(uuid4())
    future_id = str(uuid4())
    topic = "dsm/prod/app/interacao/tela"

    with caplog.at_level(logging.DEBUG, logger="gateway.analytics.mqtt_consumer"):
        assert await consumer.handle_message(
            topic, _valid_event_json(now=now, event_id=dup_id)
        ) is True
        assert await consumer.handle_message(
            topic, _valid_event_json(now=now, event_id=dup_id)
        ) is False
        assert caplog.records == []

        assert await consumer.handle_message(
            topic,
            _valid_event_json(now=now - timedelta(seconds=3601), event_id=old_id),
        ) is False
        assert await consumer.handle_message(
            topic,
            _valid_event_json(now=now + timedelta(seconds=61), event_id=future_id),
        ) is False

    assert len(caplog.records) == 2
    assert all(record.levelno == logging.DEBUG for record in caplog.records)
    entries = [json.loads(record.getMessage()) for record in caplog.records]
    assert entries[0]["event"] == "mqtt_event_discarded_timestamp"
    assert entries[0]["topic"] == topic
    assert entries[0]["event_id"] == old_id
    assert entries[0]["reason"] == "timestamp_too_old"
    assert entries[1]["event"] == "mqtt_event_discarded_timestamp"
    assert entries[1]["topic"] == topic
    assert entries[1]["event_id"] == future_id
    assert entries[1]["reason"] == "timestamp_in_future"
