import asyncio
import logging
from collections.abc import Callable
from contextlib import suppress
from typing import Any

import aiomqtt
import asyncpg
from schemas import TelemetryEvent

from ingestor.config import IngestorConfig
from ingestor.dedup_cache import SlidingWindowDeduplicationCache
from ingestor.logging_config import log_structured
from ingestor.processor import MessageProcessor
from ingestor.repository import EventRepository

DB_CONNECT_EXCEPTIONS = (
    asyncpg.PostgresError,
    asyncpg.InterfaceError,
    asyncpg.InternalClientError,
    OSError,
    TimeoutError,
)

MQTT_PROTOCOL_MAP: dict[int, aiomqtt.ProtocolVersion] = {
    3: aiomqtt.ProtocolVersion.V31,
    4: aiomqtt.ProtocolVersion.V311,
    5: aiomqtt.ProtocolVersion.V5,
}

QueueItem = tuple[str, TelemetryEvent] | None


async def _wait_for_reconnect(stop_event: asyncio.Event, delay: float) -> None:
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


class IngestorService:
    def __init__(
        self,
        config: IngestorConfig,
        repository: EventRepository,
        processor: MessageProcessor | None = None,
        client_factory: Callable[..., Any] = aiomqtt.Client,
        logger: logging.Logger | None = None,
    ) -> None:
        self._config = config
        self._repository = repository
        self._logger = logger or logging.getLogger("ingestor")
        self._processor = (
            processor
            if processor is not None
            else MessageProcessor(
                repository=repository,
                logger=self._logger,
                max_payload_bytes=config.max_payload_bytes,
                max_log_payload_chars=config.max_log_payload_chars,
                dedup_cache=SlidingWindowDeduplicationCache(
                    max_size=config.dedup_cache_max_size,
                    ttl_seconds=config.dedup_cache_ttl_seconds,
                ),
            )
        )
        self._client_factory = client_factory
        self._stop_event = asyncio.Event()
        self._active_stop_event: asyncio.Event | None = None
        self._is_running = False

    @property
    def is_running(self) -> bool:
        return self._is_running

    def stop(self) -> None:
        self._stop_event.set()
        if self._active_stop_event is not None:
            self._active_stop_event.set()

    async def run(self, stop_event: asyncio.Event | None = None) -> None:
        target_stop = stop_event or self._stop_event
        self._active_stop_event = target_stop
        self._is_running = True
        log_structured(
            self._logger,
            logging.INFO,
            "ingestor_starting",
            mqtt_host=self._config.mqtt_host,
            mqtt_port=self._config.mqtt_port,
            mqtt_topic=self._config.mqtt_topic,
            mqtt_qos=self._config.mqtt_qos,
            mqtt_protocol_version=self._config.mqtt_protocol_version,
            queue_max_size=self._config.queue_max_size,
            batch_size=self._config.batch_size,
        )

        queue: asyncio.Queue[QueueItem] = asyncio.Queue(
            maxsize=self._config.queue_max_size
        )
        mqtt_task: asyncio.Task[None] | None = None
        writer_task: asyncio.Task[None] | None = None

        try:
            connected = await self._connect_repository(target_stop)
            if connected:
                writer_task = asyncio.create_task(self._batch_writer_loop(queue))
                mqtt_task = asyncio.create_task(
                    self._run_mqtt_loop(target_stop, queue)
                )
                done, _ = await asyncio.wait(
                    {mqtt_task, writer_task},
                    return_when=asyncio.FIRST_COMPLETED,
                )
                if writer_task in done and not mqtt_task.done():
                    mqtt_task.cancel()
                    with suppress(asyncio.CancelledError):
                        await mqtt_task
                    writer_task.result()
                elif mqtt_task in done:
                    mqtt_task.result()
                    await self._shutdown_writer(queue, writer_task)
        finally:
            try:
                if mqtt_task is not None and not mqtt_task.done():
                    mqtt_task.cancel()
                    with suppress(asyncio.CancelledError):
                        await mqtt_task
                if writer_task is not None and not writer_task.done():
                    writer_task.cancel()
                    with suppress(asyncio.CancelledError):
                        await writer_task
            finally:
                await self._repository.close()
                self._active_stop_event = None
                self._is_running = False
                log_structured(self._logger, logging.INFO, "ingestor_stopped")

    async def _shutdown_writer(
        self,
        queue: asyncio.Queue[QueueItem],
        writer_task: asyncio.Task[None],
    ) -> None:
        put_task: asyncio.Task[None] | None = None
        try:
            if not writer_task.done():
                put_task = asyncio.create_task(queue.put(None))
                done, _ = await asyncio.wait(
                    {put_task, writer_task},
                    return_when=asyncio.FIRST_COMPLETED,
                )
                if put_task not in done:
                    put_task.cancel()
                    with suppress(asyncio.CancelledError):
                        await put_task
            await writer_task
        except BaseException:
            if put_task is not None and not put_task.done():
                put_task.cancel()
                with suppress(asyncio.CancelledError):
                    await put_task
            if not writer_task.done():
                writer_task.cancel()
                with suppress(asyncio.CancelledError):
                    await writer_task
            raise

    async def _connect_repository(self, stop_event: asyncio.Event) -> bool:
        delay = self._config.reconnect_initial_delay

        while True:
            try:
                await self._repository.connect()
                return True
            except DB_CONNECT_EXCEPTIONS as exc:
                if stop_event.is_set():
                    return False
                log_structured(
                    self._logger,
                    logging.ERROR,
                    "db_connection_failed",
                    error=str(exc),
                    error_type=type(exc).__name__,
                    retry_in_seconds=delay,
                )
                await _wait_for_reconnect(stop_event, delay)
                if stop_event.is_set():
                    return False
                delay = min(delay * 2, self._config.reconnect_max_delay)

    def _build_client_kwargs(self) -> dict[str, Any]:
        protocol = MQTT_PROTOCOL_MAP[self._config.mqtt_protocol_version]
        kwargs: dict[str, Any] = {
            "hostname": self._config.mqtt_host,
            "port": self._config.mqtt_port,
            "username": self._config.mqtt_username,
            "password": self._config.mqtt_password,
            "keepalive": self._config.mqtt_keepalive,
            "identifier": self._config.mqtt_client_id,
            "protocol": protocol,
            "max_queued_incoming_messages": self._config.mqtt_max_queued_messages,
        }
        if self._config.mqtt_clean_session is not None:
            if protocol == aiomqtt.ProtocolVersion.V5:
                kwargs["clean_start"] = self._config.mqtt_clean_session
            else:
                kwargs["clean_session"] = self._config.mqtt_clean_session
        return kwargs

    async def _run_mqtt_loop(
        self,
        stop_event: asyncio.Event,
        queue: asyncio.Queue[QueueItem],
    ) -> None:
        delay = self._config.reconnect_initial_delay

        while not stop_event.is_set():
            try:
                async with self._client_factory(**self._build_client_kwargs()) as client:
                    suback = await client.subscribe(
                        self._config.mqtt_topic,
                        qos=self._config.mqtt_qos,
                    )
                    failed_codes = _extract_failed_suback_codes(suback)
                    if failed_codes:
                        log_structured(
                            self._logger,
                            logging.ERROR,
                            "mqtt_subscribe_rejected",
                            topic=self._config.mqtt_topic,
                            qos=self._config.mqtt_qos,
                            reason_codes=[str(code) for code in failed_codes],
                        )
                        raise aiomqtt.MqttError(
                            f"Assinatura rejeitada pelo broker para {self._config.mqtt_topic}: "
                            f"{failed_codes[0]}"
                        )

                    delay = self._config.reconnect_initial_delay
                    log_structured(
                        self._logger,
                        logging.INFO,
                        "mqtt_connected_and_subscribed",
                        mqtt_host=self._config.mqtt_host,
                        mqtt_port=self._config.mqtt_port,
                        topic=self._config.mqtt_topic,
                        qos=self._config.mqtt_qos,
                    )
                    await self._consume_messages(client, stop_event, queue)
            except aiomqtt.MqttError as exc:
                if stop_event.is_set():
                    break
                log_structured(
                    self._logger,
                    logging.WARNING,
                    "mqtt_connection_lost",
                    error=str(exc),
                    retry_in_seconds=delay,
                )
                await _wait_for_reconnect(stop_event, delay)
                delay = min(delay * 2, self._config.reconnect_max_delay)

    async def _consume_messages(
        self,
        client: Any,
        stop_event: asyncio.Event,
        queue: asyncio.Queue[QueueItem],
    ) -> None:
        # Disputa stop_event apenas na leitura do próximo item para não descartar evento em voo.
        messages_iter = aiter(client.messages)
        stop_task = asyncio.create_task(stop_event.wait())
        next_task: asyncio.Task[Any] | None = None
        try:
            while not stop_event.is_set():
                next_task = asyncio.create_task(anext(messages_iter))
                done, _ = await asyncio.wait(
                    {next_task, stop_task},
                    return_when=asyncio.FIRST_COMPLETED,
                )
                if next_task in done:
                    current_next = next_task
                    next_task = None
                    try:
                        message = current_next.result()
                    except StopAsyncIteration:
                        break
                    topic = str(message.topic)
                    _, event = self._processor.prepare_message(
                        topic=topic,
                        payload=message.payload,
                    )
                    if event is not None:
                        if queue.full():
                            log_structured(
                                self._logger,
                                logging.WARNING,
                                "backpressure_queue_full",
                                queue_size=queue.qsize(),
                                queue_max_size=queue.maxsize,
                                event_id=event.event_id,
                                topic=topic,
                            )
                        await queue.put((topic, event))
                else:
                    break
        finally:
            if next_task is not None:
                if not next_task.done():
                    next_task.cancel()
                with suppress(
                    asyncio.CancelledError, StopAsyncIteration, aiomqtt.MqttError
                ):
                    await next_task
            if not stop_task.done():
                stop_task.cancel()
                with suppress(asyncio.CancelledError):
                    await stop_task

    async def _batch_writer_loop(self, queue: asyncio.Queue[QueueItem]) -> None:
        loop = asyncio.get_running_loop()
        batch_size = self._config.batch_size
        flush_interval = self._config.batch_flush_interval_seconds

        while True:
            first_item = await queue.get()
            if first_item is None:
                queue.task_done()
                return

            batch: list[tuple[str, TelemetryEvent]] = [first_item]
            shutdown = False
            deadline = loop.time() + flush_interval

            while len(batch) < batch_size:
                try:
                    item = queue.get_nowait()
                except asyncio.QueueEmpty:
                    remaining = deadline - loop.time()
                    if remaining <= 0:
                        break
                    try:
                        item = await asyncio.wait_for(queue.get(), timeout=remaining)
                    except TimeoutError:
                        break

                if item is None:
                    queue.task_done()
                    shutdown = True
                    break
                batch.append(item)

            try:
                await self._processor.persist_batch(batch)
            finally:
                for _ in batch:
                    queue.task_done()

            if shutdown:
                return
