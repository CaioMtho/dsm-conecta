from __future__ import annotations

import asyncio
import inspect
import json
import logging
from collections.abc import Awaitable, Callable
from contextlib import suppress
from datetime import UTC, datetime
from typing import Any, Literal

import aiomqtt
from pydantic import ValidationError
from schemas import TelemetryEvent

from gateway.analytics.engine import RealtimeAnalyticsEngine
from gateway.analytics.models import AnomalyAlert

DEFAULT_MQTT_TOPIC = "dsm/prod/#"
DEFAULT_MQTT_QOS = 1
DEFAULT_INITIAL_BACKOFF = 1.0
DEFAULT_MAX_BACKOFF = 30.0
DEFAULT_MAX_PAYLOAD_BYTES = 65536
DEFAULT_MAX_LOG_PAYLOAD_CHARS = 1024

MqttStatus = Literal["up", "down", "disabled"]
AnalyticsListener = Callable[
    [TelemetryEvent, AnomalyAlert | None],
    Awaitable[None] | None,
]
WaitFn = Callable[[asyncio.Event, float], Awaitable[None]]


def _log_json(
    logger: logging.Logger,
    level: int,
    event: str,
    **fields: Any,
) -> None:
    payload = {
        "timestamp": datetime.now(UTC).isoformat(),
        "level": logging.getLevelName(level),
        "event": event,
        **fields,
    }
    logger.log(
        level,
        json.dumps(payload, ensure_ascii=False, default=str),
        extra={"structured": payload},
    )


async def _default_wait_for_reconnect(stop_event: asyncio.Event, delay: float) -> None:
    try:
        await asyncio.wait_for(stop_event.wait(), timeout=delay)
    except TimeoutError:
        pass


def _is_failed_reason_code(reason_code: Any) -> bool:
    if getattr(reason_code, "is_failure", False):
        return True
    return isinstance(reason_code, int) and reason_code >= 128


def _extract_failed_suback_codes(result: Any) -> list[Any]:
    if result is None:
        return []
    codes = result if isinstance(result, (list, tuple)) else (result,)
    return [code for code in codes if _is_failed_reason_code(code)]


class MqttAnalyticsConsumer:
    def __init__(
        self,
        *,
        engine: RealtimeAnalyticsEngine,
        host: str,
        port: int = 1883,
        username: str | None = None,
        password: str | None = None,
        topic: str = DEFAULT_MQTT_TOPIC,
        qos: int = DEFAULT_MQTT_QOS,
        initial_backoff: float = DEFAULT_INITIAL_BACKOFF,
        max_backoff: float = DEFAULT_MAX_BACKOFF,
        max_payload_bytes: int = DEFAULT_MAX_PAYLOAD_BYTES,
        client_factory: Callable[..., Any] | None = None,
        wait_fn: WaitFn = _default_wait_for_reconnect,
        on_status_change: Callable[[MqttStatus], None] | None = None,
        logger: logging.Logger | None = None,
    ) -> None:
        self._engine = engine
        self._host = host
        self._port = port
        self._username = username
        self._password = password
        self._topic = topic
        self._qos = qos
        self._initial_backoff = initial_backoff
        self._max_backoff = max_backoff
        self._max_payload_bytes = max_payload_bytes
        self._client_factory = client_factory
        self._wait_fn = wait_fn
        self._on_status_change = on_status_change
        self._logger = logger or logging.getLogger("gateway.analytics.mqtt_consumer")

        self._listeners: list[AnalyticsListener] = []
        self._stop_event = asyncio.Event()
        self._task: asyncio.Task[None] | None = None
        self._status: MqttStatus = "down"

    @property
    def status(self) -> MqttStatus:
        return self._status

    def add_listener(self, listener: AnalyticsListener) -> None:
        if listener not in self._listeners:
            self._listeners.append(listener)

    def remove_listener(self, listener: AnalyticsListener) -> None:
        with suppress(ValueError):
            self._listeners.remove(listener)

    def _set_status(self, status: MqttStatus) -> None:
        self._status = status
        if self._on_status_change is not None:
            self._on_status_change(status)

    def _build_client_kwargs(self) -> dict[str, Any]:
        kwargs: dict[str, Any] = {
            "hostname": self._host,
            "port": self._port,
        }
        if self._username:
            kwargs["username"] = self._username
        if self._password:
            kwargs["password"] = self._password
        return kwargs

    async def start(self) -> None:
        if self._task is not None and not self._task.done():
            return
        self._stop_event = asyncio.Event()
        self._set_status("down")
        self._task = asyncio.create_task(
            self.run(stop_event=self._stop_event),
            name="gateway-mqtt-analytics-consumer",
        )

    async def stop(self) -> None:
        self._stop_event.set()
        if self._task is not None:
            if not self._task.done():
                try:
                    await asyncio.wait_for(self._task, timeout=5.0)
                except TimeoutError:
                    self._task.cancel()
                    with suppress(asyncio.CancelledError):
                        await self._task
            self._task = None
        self._set_status("down")

    async def handle_message(
        self,
        topic: str,
        payload: bytes | bytearray | str,
    ) -> bool:
        if topic.endswith("/status"):
            return False

        raw_text = self._decode_payload(topic, payload)
        if raw_text is None:
            return False

        try:
            event = TelemetryEvent.model_validate_json(raw_text)
        except (ValidationError, ValueError) as exc:
            extra: dict[str, Any] = {
                "topic": topic,
                "error": str(exc),
                "raw_payload": raw_text[:DEFAULT_MAX_LOG_PAYLOAD_CHARS],
            }
            if isinstance(exc, ValidationError):
                extra["validation_errors"] = exc.errors(include_url=False)
            _log_json(self._logger, logging.WARNING, "mqtt_message_discarded", **extra)
            return False

        result = self._engine.ingest(event)
        if not result.accepted:
            if result.discard_reason in ("timestamp_too_old", "timestamp_in_future"):
                _log_json(
                    self._logger,
                    logging.DEBUG,
                    "mqtt_event_discarded_timestamp",
                    topic=topic,
                    event_id=event.event_id,
                    reason=result.discard_reason,
                )
            return False

        await self._notify_listeners(event, result.alert)
        return True

    def _decode_payload(
        self,
        topic: str,
        payload: bytes | bytearray | str,
    ) -> str | None:
        if isinstance(payload, str):
            size = len(payload.encode("utf-8"))
            if size > self._max_payload_bytes:
                _log_json(
                    self._logger,
                    logging.WARNING,
                    "mqtt_message_discarded",
                    topic=topic,
                    error=f"Payload excede o limite de {self._max_payload_bytes} bytes.",
                    raw_payload=payload[:DEFAULT_MAX_LOG_PAYLOAD_CHARS],
                )
                return None
            return payload

        raw_bytes = bytes(payload)
        if len(raw_bytes) > self._max_payload_bytes:
            _log_json(
                self._logger,
                logging.WARNING,
                "mqtt_message_discarded",
                topic=topic,
                error=f"Payload excede o limite de {self._max_payload_bytes} bytes.",
                raw_payload=raw_bytes[:DEFAULT_MAX_LOG_PAYLOAD_CHARS].decode(
                    "utf-8", errors="replace"
                ),
            )
            return None

        try:
            return raw_bytes.decode("utf-8")
        except UnicodeDecodeError as exc:
            _log_json(
                self._logger,
                logging.WARNING,
                "mqtt_message_discarded",
                topic=topic,
                error=f"Payload não UTF-8: {exc}",
                raw_payload=repr(raw_bytes[:DEFAULT_MAX_LOG_PAYLOAD_CHARS]),
            )
            return None

    async def _notify_listeners(
        self,
        event: TelemetryEvent,
        alert: AnomalyAlert | None,
    ) -> None:
        for listener in list(self._listeners):
            try:
                outcome = listener(event, alert)
                if inspect.isawaitable(outcome):
                    await outcome
            # Isola falhas de listeners externos (ex.: WebSocket) para não interromper o loop MQTT.
            except Exception as exc:  # noqa: BLE001
                _log_json(
                    self._logger,
                    logging.ERROR,
                    "mqtt_listener_error",
                    event_id=event.event_id,
                    error=str(exc),
                    error_type=type(exc).__name__,
                )

    async def run(self, stop_event: asyncio.Event | None = None) -> None:
        target_stop = stop_event or self._stop_event
        delay = self._initial_backoff
        clean_disconnect_streak = False
        factory = self._client_factory or aiomqtt.Client

        try:
            while not target_stop.is_set():
                try:
                    async with factory(**self._build_client_kwargs()) as client:
                        suback = await client.subscribe(self._topic, qos=self._qos)
                        failed_codes = _extract_failed_suback_codes(suback)
                        if failed_codes:
                            _log_json(
                                self._logger,
                                logging.ERROR,
                                "mqtt_subscribe_rejected",
                                topic=self._topic,
                                qos=self._qos,
                                reason_codes=[str(code) for code in failed_codes],
                            )
                            raise aiomqtt.MqttError(
                                f"Assinatura rejeitada para {self._topic}: {failed_codes[0]}"
                            )

                        if not clean_disconnect_streak:
                            delay = self._initial_backoff
                        self._set_status("up")
                        _log_json(
                            self._logger,
                            logging.INFO,
                            "mqtt_connected_and_subscribed",
                            mqtt_host=self._host,
                            mqtt_port=self._port,
                            topic=self._topic,
                            qos=self._qos,
                        )
                        consumed_any = await self._consume_messages(client, target_stop)
                        if consumed_any:
                            delay = self._initial_backoff
                            clean_disconnect_streak = False

                    if not target_stop.is_set():
                        self._set_status("down")
                        _log_json(
                            self._logger,
                            logging.WARNING,
                            "mqtt_connection_closed",
                            mqtt_host=self._host,
                            mqtt_port=self._port,
                            retry_in_seconds=delay,
                        )
                        await self._wait_fn(target_stop, delay)
                        delay = min(delay * 2, self._max_backoff)
                        clean_disconnect_streak = True
                except (aiomqtt.MqttError, OSError) as exc:
                    clean_disconnect_streak = False
                    self._set_status("down")
                    if target_stop.is_set():
                        break
                    _log_json(
                        self._logger,
                        logging.WARNING,
                        "mqtt_connection_lost",
                        mqtt_host=self._host,
                        mqtt_port=self._port,
                        error=str(exc),
                        retry_in_seconds=delay,
                    )
                    await self._wait_fn(target_stop, delay)
                    delay = min(delay * 2, self._max_backoff)
        finally:
            self._set_status("down")

    async def _consume_messages(
        self,
        client: Any,
        stop_event: asyncio.Event,
    ) -> bool:
        # Disputa stop_event na leitura da próxima mensagem para encerramento imediato.
        messages_iter = aiter(client.messages)
        stop_task = asyncio.create_task(stop_event.wait())
        consumed_any = False
        try:
            while not stop_event.is_set():
                next_task = asyncio.create_task(anext(messages_iter))
                done, _ = await asyncio.wait(
                    {next_task, stop_task},
                    return_when=asyncio.FIRST_COMPLETED,
                )
                if next_task in done:
                    try:
                        message = next_task.result()
                    except StopAsyncIteration:
                        break
                    consumed_any = True
                    await self.handle_message(
                        topic=str(message.topic),
                        payload=message.payload,
                    )
                else:
                    next_task.cancel()
                    with suppress(asyncio.CancelledError, StopAsyncIteration):
                        await next_task
                    break
        finally:
            if not stop_task.done():
                stop_task.cancel()
                with suppress(asyncio.CancelledError):
                    await stop_task
        return consumed_any
