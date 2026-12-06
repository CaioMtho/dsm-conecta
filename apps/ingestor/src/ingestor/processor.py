import json
import logging
from collections.abc import Sequence
from enum import Enum
from typing import Any

import asyncpg
from pydantic import ValidationError
from schemas import TelemetryEvent

from ingestor.dedup_cache import (
    EventDedupKey,
    SlidingWindowDeduplicationCache,
    make_dedup_key,
)
from ingestor.logging_config import log_structured
from ingestor.repository import EventRepository

VALID_STATUS_VALUES: frozenset[str] = frozenset({"online", "offline"})
DEFAULT_MAX_PAYLOAD_BYTES = 65536
DEFAULT_MAX_LOG_PAYLOAD_CHARS = 4096
PERSISTENCE_EXCEPTIONS = (
    asyncpg.PostgresError,
    asyncpg.InterfaceError,
    asyncpg.InternalClientError,
    OSError,
    TimeoutError,
    RuntimeError,
    TypeError,
    ValueError,
)


def _supports_batch_insert(repository: EventRepository) -> bool:
    has_class_method = any(
        "insert_events_batch" in cls.__dict__ for cls in type(repository).__mro__
    )
    has_instance_method = "insert_events_batch" in getattr(repository, "__dict__", {})
    if not (has_class_method or has_instance_method):
        return False
    return callable(getattr(repository, "insert_events_batch", None))


def _reject_json_constant(token: str) -> Any:
    raise ValueError(f"Constante JSON não permitida pela RFC 8259: {token}")


def _contains_nul_character(value: Any) -> bool:
    stack: list[Any] = [value]
    while stack:
        current = stack.pop()
        if isinstance(current, str):
            if "\x00" in current:
                return True
        elif isinstance(current, dict):
            stack.extend(current.keys())
            stack.extend(current.values())
        elif isinstance(current, list):
            stack.extend(current)
    return False


class ProcessingStatus(str, Enum):
    PERSISTED = "persisted"
    DUPLICATE_IGNORED = "duplicate_ignored"
    STATUS_RECORDED = "status_recorded"
    DISCARDED = "discarded"
    PERSISTENCE_ERROR = "persistence_error"


class MessageProcessor:
    def __init__(
        self,
        repository: EventRepository,
        logger: logging.Logger | None = None,
        max_payload_bytes: int = DEFAULT_MAX_PAYLOAD_BYTES,
        max_log_payload_chars: int = DEFAULT_MAX_LOG_PAYLOAD_CHARS,
        dedup_cache: SlidingWindowDeduplicationCache | None = None,
    ) -> None:
        self._repository = repository
        self._logger = logger or logging.getLogger("ingestor")
        self._max_payload_bytes = max_payload_bytes
        self._max_log_payload_chars = max_log_payload_chars
        self._dedup_cache = (
            dedup_cache
            if dedup_cache is not None
            else SlidingWindowDeduplicationCache()
        )

    def prepare_message(
        self,
        topic: str,
        payload: bytes | bytearray | str,
    ) -> tuple[ProcessingStatus | None, TelemetryEvent | None]:
        raw_text = self._decode_payload(topic, payload)
        if raw_text is None:
            return ProcessingStatus.DISCARDED, None

        if topic.endswith("/status"):
            return self._process_status_message(topic, raw_text), None

        event = self._validate_telemetry_event(topic, raw_text)
        if event is None:
            return ProcessingStatus.DISCARDED, None

        if self._dedup_cache.contains(make_dedup_key(event)):
            self._log_duplicate(topic, event, dedup_layer="cache")
            return ProcessingStatus.DUPLICATE_IGNORED, None

        return None, event

    async def process_message(
        self,
        topic: str,
        payload: bytes | bytearray | str,
    ) -> ProcessingStatus:
        status, event = self.prepare_message(topic, payload)
        if status is not None or event is None:
            return status or ProcessingStatus.DISCARDED
        return await self._persist_single(topic, event)

    async def persist_batch(
        self,
        items: Sequence[tuple[str, TelemetryEvent]],
    ) -> list[ProcessingStatus]:
        if not items:
            return []

        statuses: list[ProcessingStatus | None] = [None] * len(items)
        pending: list[tuple[int, str, TelemetryEvent]] = []

        for idx, (topic, event) in enumerate(items):
            if self._dedup_cache.contains(make_dedup_key(event)):
                self._log_duplicate(topic, event, dedup_layer="cache")
                statuses[idx] = ProcessingStatus.DUPLICATE_IGNORED
            else:
                pending.append((idx, topic, event))

        if not pending:
            return [status for status in statuses if status is not None]

        if _supports_batch_insert(self._repository):
            grouped: dict[EventDedupKey, list[tuple[int, str, TelemetryEvent]]] = {}
            for entry in pending:
                grouped.setdefault(make_dedup_key(entry[2]), []).append(entry)

            unique_groups = list(grouped.items())
            unique_events = [entries[0][2] for _, entries in unique_groups]

            try:
                results = await self._repository.insert_events_batch(unique_events)
                if (
                    not isinstance(results, Sequence)
                    or isinstance(results, (str, bytes, bytearray))
                    or len(results) != len(unique_events)
                ):
                    raise ValueError(
                        "insert_events_batch retornou resultado incompatível "
                        f"({len(results) if isinstance(results, Sequence) else type(results).__name__} "
                        f"para {len(unique_events)} eventos)."
                    )
            except PERSISTENCE_EXCEPTIONS as exc:
                batch_size = len(pending)
                for idx, topic, event in pending:
                    self._log_persistence_failed(
                        topic, event, exc, batch_size=batch_size
                    )
                    statuses[idx] = ProcessingStatus.PERSISTENCE_ERROR
                return [status for status in statuses if status is not None]

            for (dedup_key, entries), inserted in zip(
                unique_groups, results, strict=True
            ):
                self._dedup_cache.add(dedup_key)
                first_idx, first_topic, first_event = entries[0]
                if inserted is False:
                    self._log_duplicate(first_topic, first_event, dedup_layer="database")
                    statuses[first_idx] = ProcessingStatus.DUPLICATE_IGNORED
                else:
                    self._log_persisted(first_topic, first_event)
                    statuses[first_idx] = ProcessingStatus.PERSISTED

                for dup_idx, dup_topic, dup_event in entries[1:]:
                    self._log_duplicate(dup_topic, dup_event, dedup_layer="cache")
                    statuses[dup_idx] = ProcessingStatus.DUPLICATE_IGNORED
        else:
            for offset, (idx, topic, event) in enumerate(pending):
                statuses[idx] = await self._persist_single(
                    topic,
                    event,
                    check_cache=offset > 0,
                )

        return [status for status in statuses if status is not None]

    async def _persist_single(
        self,
        topic: str,
        event: TelemetryEvent,
        *,
        check_cache: bool = False,
    ) -> ProcessingStatus:
        dedup_key = make_dedup_key(event)
        if check_cache and self._dedup_cache.contains(dedup_key):
            self._log_duplicate(topic, event, dedup_layer="cache")
            return ProcessingStatus.DUPLICATE_IGNORED

        try:
            inserted = await self._repository.insert_event(event)
        except PERSISTENCE_EXCEPTIONS as exc:
            self._log_persistence_failed(topic, event, exc)
            return ProcessingStatus.PERSISTENCE_ERROR

        self._dedup_cache.add(dedup_key)
        if inserted is False:
            self._log_duplicate(topic, event, dedup_layer="database")
            return ProcessingStatus.DUPLICATE_IGNORED

        self._log_persisted(topic, event)
        return ProcessingStatus.PERSISTED

    def _log_persisted(self, topic: str, event: TelemetryEvent) -> None:
        log_structured(
            self._logger,
            logging.INFO,
            "event_persisted",
            topic=topic,
            event_id=event.event_id,
            session_id=event.session_id,
            source=event.source.value,
            category=event.category.value,
        )

    def _log_duplicate(
        self,
        topic: str,
        event: TelemetryEvent,
        *,
        dedup_layer: str,
    ) -> None:
        log_structured(
            self._logger,
            logging.INFO,
            "event_duplicate_ignored",
            topic=topic,
            event_id=event.event_id,
            event_timestamp=event.timestamp.isoformat(),
            source=event.source.value,
            dedup_layer=dedup_layer,
        )

    def _log_persistence_failed(
        self,
        topic: str,
        event: TelemetryEvent,
        exc: Exception,
        *,
        batch_size: int | None = None,
    ) -> None:
        extra: dict[str, Any] = {
            "topic": topic,
            "event_id": event.event_id,
            "session_id": event.session_id,
            "error": str(exc),
            "error_type": type(exc).__name__,
        }
        if batch_size is not None:
            extra["batch_size"] = batch_size
        log_structured(self._logger, logging.ERROR, "persistence_failed", **extra)

    def _decode_payload(
        self,
        topic: str,
        payload: bytes | bytearray | str,
    ) -> str | None:
        if isinstance(payload, str):
            raw_size = len(payload.encode("utf-8"))
            if raw_size > self._max_payload_bytes:
                self._log_discarded(
                    topic=topic,
                    error=(
                        f"Payload excede o limite de {self._max_payload_bytes} bytes "
                        f"({raw_size} bytes)."
                    ),
                    raw_payload=payload,
                    raw_size=raw_size,
                )
                return None
            return payload

        raw_bytes = bytes(payload)
        raw_size = len(raw_bytes)
        if raw_size > self._max_payload_bytes:
            preview = raw_bytes[: self._max_log_payload_chars].decode(
                "utf-8", errors="replace"
            )
            self._log_discarded(
                topic=topic,
                error=(
                    f"Payload excede o limite de {self._max_payload_bytes} bytes "
                    f"({raw_size} bytes)."
                ),
                raw_payload=preview,
                raw_size=raw_size,
                force_truncated=True,
            )
            return None

        try:
            return raw_bytes.decode("utf-8")
        except UnicodeDecodeError as exc:
            sample = raw_bytes[: self._max_log_payload_chars]
            self._log_discarded(
                topic=topic,
                error=f"Payload não UTF-8: {exc}",
                raw_payload=repr(sample),
                raw_size=raw_size,
                force_truncated=raw_size > self._max_log_payload_chars,
            )
            return None

    def _process_status_message(self, topic: str, raw_text: str) -> ProcessingStatus:
        try:
            data = json.loads(raw_text, parse_constant=_reject_json_constant)
        except (json.JSONDecodeError, ValueError, RecursionError) as exc:
            self._log_discarded(
                topic=topic,
                error=f"JSON de status inválido: {exc}",
                raw_payload=raw_text,
            )
            return ProcessingStatus.DISCARDED

        if not isinstance(data, dict) or data.get("status") not in VALID_STATUS_VALUES:
            self._log_discarded(
                topic=topic,
                error="Payload de status deve conter {'status': 'online' | 'offline'}",
                raw_payload=raw_text,
            )
            return ProcessingStatus.DISCARDED

        log_structured(
            self._logger,
            logging.INFO,
            "device_status_received",
            topic=topic,
            status=data["status"],
        )
        return ProcessingStatus.STATUS_RECORDED

    def _validate_telemetry_event(
        self,
        topic: str,
        raw_text: str,
    ) -> TelemetryEvent | None:
        try:
            data = json.loads(raw_text, parse_constant=_reject_json_constant)
        except (json.JSONDecodeError, ValueError, RecursionError) as exc:
            self._log_discarded(
                topic=topic,
                error=f"JSON malformado: {exc}",
                raw_payload=raw_text,
            )
            return None

        if not isinstance(data, dict):
            self._log_discarded(
                topic=topic,
                error="Payload JSON deve ser um objeto.",
                raw_payload=raw_text,
            )
            return None

        if _contains_nul_character(data):
            self._log_discarded(
                topic=topic,
                error="Payload contém caractere NUL (\\u0000) incompatível com JSONB.",
                raw_payload=raw_text,
            )
            return None

        # Exige schema_version explícito na entrada MQTT para impedir fallback silencioso do default.
        if "schema_version" not in data:
            self._log_discarded(
                topic=topic,
                error="Campo obrigatório 'schema_version' ausente.",
                raw_payload=raw_text,
            )
            return None

        try:
            return TelemetryEvent.model_validate(data)
        except ValidationError as exc:
            self._log_discarded(
                topic=topic,
                error=str(exc),
                raw_payload=raw_text,
                validation_errors=exc.errors(include_url=False),
            )
            return None

    def _log_discarded(
        self,
        topic: str,
        error: str,
        raw_payload: str,
        validation_errors: list[dict] | None = None,
        raw_size: int | None = None,
        force_truncated: bool = False,
    ) -> None:
        truncated = force_truncated or len(raw_payload) > self._max_log_payload_chars
        logged_payload = (
            raw_payload[: self._max_log_payload_chars] if truncated else raw_payload
        )
        extra: dict[str, Any] = {
            "topic": topic,
            "error": error,
            "raw_payload": logged_payload,
        }
        if truncated:
            extra["raw_payload_truncated"] = True
            extra["raw_payload_size"] = (
                raw_size if raw_size is not None else len(raw_payload)
            )
        if validation_errors is not None:
            extra["validation_errors"] = validation_errors
        log_structured(self._logger, logging.WARNING, "message_discarded", **extra)
