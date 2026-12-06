import asyncio
import io
import json
import logging
import uuid
from datetime import UTC, datetime
from unittest.mock import AsyncMock

import asyncpg
import pytest
from ingestor.logging_config import JsonLogFormatter
from ingestor.processor import MessageProcessor, ProcessingStatus
from schemas import EventCategory, EventSource, TelemetryEvent

VALID_EVENT_ID = "550e8400-e29b-41d4-a716-446655440000"
VALID_SESSION_ID = "6ba7b810-9dad-11d1-80b4-00c04fd430c8"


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


def _valid_payload_dict(**overrides) -> dict:
    data = {
        "schema_version": "1.0",
        "timestamp": "2026-11-21T18:00:00Z",
        "event_id": VALID_EVENT_ID,
        "session_id": VALID_SESSION_ID,
        "source": "app_mobile",
        "category": "interacao_tela",
        "payload": {"screen_name": "cursos", "duration_seconds": 3.5},
    }
    data.update(overrides)
    return data


async def test_processor_persists_valid_telemetry_event():
    repo = AsyncMock()
    repo.insert_event.return_value = True
    logger, stream = _make_json_logger("test.processor.valid")
    processor = MessageProcessor(repository=repo, logger=logger)

    raw_bytes = json.dumps(_valid_payload_dict()).encode("utf-8")
    status = await processor.process_message("dsm/prod/app/interacao/tela", raw_bytes)

    assert status == ProcessingStatus.PERSISTED
    repo.insert_event.assert_awaited_once()
    persisted: TelemetryEvent = repo.insert_event.await_args.args[0]
    assert persisted.event_id == VALID_EVENT_ID
    assert persisted.session_id == VALID_SESSION_ID
    assert persisted.source == EventSource.APP_MOBILE
    assert persisted.category == EventCategory.INTERACAO_TELA
    assert persisted.timestamp == datetime(2026, 11, 21, 18, 0, 0, tzinfo=UTC)

    log_entry = json.loads(stream.getvalue().strip())
    assert log_entry["level"] == "INFO"
    assert log_entry["event"] == "event_persisted"
    assert log_entry["topic"] == "dsm/prod/app/interacao/tela"
    assert log_entry["event_id"] == VALID_EVENT_ID


async def test_processor_logs_duplicate_when_repository_ignores_conflict():
    repo = AsyncMock()
    repo.insert_event.return_value = False
    logger, stream = _make_json_logger("test.processor.duplicate")
    processor = MessageProcessor(repository=repo, logger=logger)

    status = await processor.process_message(
        "dsm/prod/app/interacao/tela",
        json.dumps(_valid_payload_dict()).encode("utf-8"),
    )

    assert status == ProcessingStatus.DUPLICATE_IGNORED
    log_entry = json.loads(stream.getvalue().strip())
    assert log_entry["level"] == "INFO"
    assert log_entry["event"] == "event_duplicate_ignored"
    assert log_entry["event_id"] == VALID_EVENT_ID
    assert log_entry["source"] == "app_mobile"
    assert log_entry["event_timestamp"] == "2026-11-21T18:00:00+00:00"


@pytest.mark.parametrize("status_value", ["online", "offline"])
async def test_processor_records_valid_device_status_without_db_insert(status_value: str):
    repo = AsyncMock()
    logger, stream = _make_json_logger(f"test.processor.status.{status_value}")
    processor = MessageProcessor(repository=repo, logger=logger)

    raw = json.dumps({"status": status_value}).encode("utf-8")
    result = await processor.process_message("dsm/prod/totem/sensor/status", raw)

    assert result == ProcessingStatus.STATUS_RECORDED
    repo.insert_event.assert_not_awaited()

    log_entry = json.loads(stream.getvalue().strip())
    assert log_entry["level"] == "INFO"
    assert log_entry["event"] == "device_status_received"
    assert log_entry["topic"] == "dsm/prod/totem/sensor/status"
    assert log_entry["status"] == status_value


@pytest.mark.parametrize("raw_text", ['{"state": "unknown"}', "{invalid-json", '{"status": NaN}'])
async def test_processor_discards_malformed_status_payload_with_json_log(raw_text: str):
    repo = AsyncMock()
    logger, stream = _make_json_logger(f"test.processor.bad_status.{hash(raw_text)}")
    processor = MessageProcessor(repository=repo, logger=logger)

    result = await processor.process_message(
        "dsm/prod/totem/sensor/status", raw_text.encode("utf-8")
    )

    assert result == ProcessingStatus.DISCARDED
    repo.insert_event.assert_not_awaited()

    log_entry = json.loads(stream.getvalue().strip())
    assert log_entry["level"] == "WARNING"
    assert log_entry["event"] == "message_discarded"
    assert log_entry["topic"] == "dsm/prod/totem/sensor/status"
    assert log_entry["raw_payload"] == raw_text
    assert log_entry["error"]


async def test_processor_discards_invalid_utf8_payload():
    repo = AsyncMock()
    logger, stream = _make_json_logger("test.processor.utf8")
    processor = MessageProcessor(repository=repo, logger=logger)

    result = await processor.process_message("dsm/prod/app/interacao/tela", b"\xff\xfe\x00")

    assert result == ProcessingStatus.DISCARDED
    repo.insert_event.assert_not_awaited()

    log_entry = json.loads(stream.getvalue().strip())
    assert log_entry["level"] == "WARNING"
    assert log_entry["event"] == "message_discarded"
    assert log_entry["topic"] == "dsm/prod/app/interacao/tela"
    assert "UTF-8" in log_entry["error"]
    assert log_entry["raw_payload"] == repr(b"\xff\xfe\x00")


async def test_processor_discards_oversized_payload_and_truncates_logged_preview():
    repo = AsyncMock()
    logger, stream = _make_json_logger("test.processor.oversized")
    processor = MessageProcessor(
        repository=repo,
        logger=logger,
        max_payload_bytes=64,
        max_log_payload_chars=20,
    )

    huge_payload = ("{" + "a" * 200 + "}").encode("utf-8")
    result = await processor.process_message("dsm/prod/app/interacao/tela", huge_payload)

    assert result == ProcessingStatus.DISCARDED
    repo.insert_event.assert_not_awaited()

    log_entry = json.loads(stream.getvalue().strip())
    assert log_entry["level"] == "WARNING"
    assert log_entry["event"] == "message_discarded"
    assert log_entry["raw_payload_truncated"] is True
    assert log_entry["raw_payload_size"] == len(huge_payload)
    assert len(log_entry["raw_payload"]) == 20


async def test_processor_truncates_large_malformed_payload_in_log():
    repo = AsyncMock()
    logger, stream = _make_json_logger("test.processor.truncate")
    processor = MessageProcessor(
        repository=repo,
        logger=logger,
        max_payload_bytes=1024,
        max_log_payload_chars=32,
    )

    raw_text = "x" * 100
    result = await processor.process_message("dsm/prod/app/interacao/tela", raw_text)

    assert result == ProcessingStatus.DISCARDED
    log_entry = json.loads(stream.getvalue().strip())
    assert log_entry["raw_payload_truncated"] is True
    assert log_entry["raw_payload_size"] == 100
    assert len(log_entry["raw_payload"]) == 32


@pytest.mark.parametrize(
    ("label", "raw_payload"),
    [
        ("malformed_json", "{not-valid-json"),
        ("json_array", '["not", "an", "object"]'),
        (
            "nan_in_payload",
            json.dumps(_valid_payload_dict()).replace("3.5", "NaN"),
        ),
        (
            "infinity_in_payload",
            json.dumps(_valid_payload_dict()).replace("3.5", "Infinity"),
        ),
        (
            "nul_byte_in_payload",
            json.dumps(_valid_payload_dict(payload={"screen_name": "home\u0000x"})),
        ),
        (
            "missing_schema_version",
            json.dumps(
                {k: v for k, v in _valid_payload_dict().items() if k != "schema_version"}
            ),
        ),
        (
            "incompatible_schema_version",
            json.dumps(_valid_payload_dict(schema_version="2.0")),
        ),
        (
            "non_uuid_event_id",
            json.dumps(_valid_payload_dict(event_id="evt_12345")),
        ),
        (
            "non_uuid_session_id",
            json.dumps(_valid_payload_dict(session_id="sim-session-abc")),
        ),
        (
            "naive_timestamp",
            json.dumps(_valid_payload_dict(timestamp="2026-11-21T18:00:00")),
        ),
        (
            "invalid_source",
            json.dumps(_valid_payload_dict(source="unknown_device")),
        ),
        (
            "invalid_category",
            json.dumps(_valid_payload_dict(category="invalid_cat")),
        ),
        (
            "extra_field",
            json.dumps(_valid_payload_dict(unexpected="value")),
        ),
        (
            "non_dict_payload",
            json.dumps(_valid_payload_dict(payload="invalid")),
        ),
    ],
)
async def test_processor_discards_invalid_messages_with_structured_json_log(
    label: str, raw_payload: str
):
    repo = AsyncMock()
    logger, stream = _make_json_logger(f"test.processor.invalid.{label}")
    processor = MessageProcessor(repository=repo, logger=logger)
    topic = "dsm/prod/app/interacao/tela"

    result = await processor.process_message(topic, raw_payload.encode("utf-8"))

    assert result == ProcessingStatus.DISCARDED
    repo.insert_event.assert_not_awaited()

    log_entry = json.loads(stream.getvalue().strip())
    assert log_entry["level"] == "WARNING"
    assert log_entry["event"] == "message_discarded"
    assert log_entry["topic"] == topic
    assert log_entry["raw_payload"] == raw_payload
    assert log_entry["error"]


async def test_processor_handles_deeply_nested_payload_without_recursion_error():
    repo = AsyncMock()
    repo.insert_event.return_value = True
    logger, _ = _make_json_logger("test.processor.deep_nesting")
    processor = MessageProcessor(repository=repo, logger=logger)

    deep_list = "[" * 600 + '"ok"' + "]" * 600
    raw = (
        '{"schema_version":"1.0","timestamp":"2026-11-21T18:00:00Z",'
        f'"event_id":"{VALID_EVENT_ID}","session_id":"{VALID_SESSION_ID}",'
        '"source":"app_mobile","category":"interacao_tela",'
        f'"payload":{{"nested":{deep_list}}}}}'
    )

    result = await processor.process_message("dsm/prod/app/interacao/tela", raw.encode("utf-8"))
    assert result == ProcessingStatus.PERSISTED


async def test_processor_continues_after_malformed_message():
    repo = AsyncMock()
    repo.insert_event.return_value = True
    logger, stream = _make_json_logger("test.processor.resilience")
    processor = MessageProcessor(repository=repo, logger=logger)

    first = await processor.process_message("dsm/prod/app/interacao/tela", b"{broken")
    second = await processor.process_message(
        "dsm/prod/totem/sensor/contagem",
        json.dumps(
            _valid_payload_dict(
                source="sensor_simulator",
                category="contagem_estande",
                payload={"visitor_count": 4},
            )
        ).encode("utf-8"),
    )

    assert first == ProcessingStatus.DISCARDED
    assert second == ProcessingStatus.PERSISTED
    repo.insert_event.assert_awaited_once()
    lines = [json.loads(line) for line in stream.getvalue().strip().splitlines()]
    assert [entry["event"] for entry in lines] == ["message_discarded", "event_persisted"]


@pytest.mark.parametrize(
    "exc",
    [
        asyncpg.PostgresError("connection dropped"),
        asyncpg.ConnectionDoesNotExistError("connection was closed in the middle of operation"),
        asyncpg.TooManyConnectionsError("sorry, too many clients already"),
        asyncpg.InterfaceError("cannot perform operation: connection is closed"),
        asyncpg.InternalClientError("internal protocol state"),
        TimeoutError("statement timed out"),
        OSError("network unreachable"),
        RuntimeError("pool unavailable"),
    ],
)
async def test_processor_handles_persistence_error_without_crashing(exc: Exception):
    repo = AsyncMock()
    repo.insert_event.side_effect = exc
    logger, stream = _make_json_logger(f"test.processor.db_error.{type(exc).__name__}")
    processor = MessageProcessor(repository=repo, logger=logger)

    result = await processor.process_message(
        "dsm/prod/app/interacao/tela",
        json.dumps(_valid_payload_dict()).encode("utf-8"),
    )

    assert result == ProcessingStatus.PERSISTENCE_ERROR
    log_entry = json.loads(stream.getvalue().strip())
    assert log_entry["level"] == "ERROR"
    assert log_entry["event"] == "persistence_failed"
    assert log_entry["topic"] == "dsm/prod/app/interacao/tela"
    assert log_entry["event_id"] == VALID_EVENT_ID
    assert log_entry["error_type"] == type(exc).__name__
    assert str(exc) in log_entry["error"]


async def test_processor_discards_oversized_string_payload_and_truncates_log():
    repo = AsyncMock()
    logger, stream = _make_json_logger("test.processor.oversized_str")
    processor = MessageProcessor(
        repository=repo,
        logger=logger,
        max_payload_bytes=32,
        max_log_payload_chars=16,
    )

    huge_text = "é" * 30
    result = await processor.process_message("dsm/prod/app/interacao/tela", huge_text)

    assert result == ProcessingStatus.DISCARDED
    repo.insert_event.assert_not_awaited()
    log_entry = json.loads(stream.getvalue().strip())
    assert log_entry["level"] == "WARNING"
    assert log_entry["event"] == "message_discarded"
    assert log_entry["raw_payload_truncated"] is True
    assert log_entry["raw_payload_size"] == len(huge_text.encode("utf-8"))
    assert len(log_entry["raw_payload"]) == 16


@pytest.mark.parametrize(
    ("raw_payload", "expected_status", "expect_insert"),
    [
        (
            bytearray(json.dumps(_valid_payload_dict()).encode("utf-8")),
            ProcessingStatus.PERSISTED,
            True,
        ),
        (bytearray(b"\xff\xfe"), ProcessingStatus.DISCARDED, False),
        (b"", ProcessingStatus.DISCARDED, False),
        ("", ProcessingStatus.DISCARDED, False),
    ],
)
async def test_processor_handles_bytearray_and_empty_payloads(
    raw_payload: bytes | bytearray | str,
    expected_status: ProcessingStatus,
    expect_insert: bool,
):
    repo = AsyncMock()
    repo.insert_event.return_value = True
    logger, _ = _make_json_logger(
        f"test.processor.edge.{expected_status.value}.{type(raw_payload).__name__}"
    )
    processor = MessageProcessor(repository=repo, logger=logger)

    result = await processor.process_message("dsm/prod/app/interacao/tela", raw_payload)

    assert result == expected_status
    if expect_insert:
        repo.insert_event.assert_awaited_once()
    else:
        repo.insert_event.assert_not_awaited()


async def test_processor_enforces_exact_max_payload_bytes_boundary():
    raw_bytes = json.dumps(_valid_payload_dict()).encode("utf-8")
    raw_str = json.dumps(
        _valid_payload_dict(event_id="550e8400-e29b-41d4-a716-446655440001")
    )
    exact_limit = len(raw_bytes)
    assert len(raw_str.encode("utf-8")) == exact_limit

    repo = AsyncMock()
    repo.insert_event.return_value = True
    logger, _ = _make_json_logger("test.processor.exact_limit")

    accepting_processor = MessageProcessor(
        repository=repo,
        logger=logger,
        max_payload_bytes=exact_limit,
    )
    rejecting_processor = MessageProcessor(
        repository=repo,
        logger=logger,
        max_payload_bytes=exact_limit - 1,
    )

    assert (
        await accepting_processor.process_message("dsm/prod/app/interacao/tela", raw_bytes)
        == ProcessingStatus.PERSISTED
    )
    assert (
        await accepting_processor.process_message("dsm/prod/app/interacao/tela", raw_str)
        == ProcessingStatus.PERSISTED
    )
    assert (
        await rejecting_processor.process_message("dsm/prod/app/interacao/tela", raw_bytes)
        == ProcessingStatus.DISCARDED
    )
    assert (
        await rejecting_processor.process_message("dsm/prod/app/interacao/tela", raw_str)
        == ProcessingStatus.DISCARDED
    )
    assert repo.insert_event.await_count == 2


async def test_processor_propagates_cancelled_error():
    repo = AsyncMock()
    repo.insert_event.side_effect = asyncio.CancelledError()
    logger, _ = _make_json_logger("test.processor.cancelled")
    processor = MessageProcessor(repository=repo, logger=logger)

    with pytest.raises(asyncio.CancelledError):
        await processor.process_message(
            "dsm/prod/app/interacao/tela",
            json.dumps(_valid_payload_dict()).encode("utf-8"),
        )


@pytest.mark.parametrize(
    "payload_override",
    [
        {"key\u0000bad": "value"},
        {"nested": ["ok", {"deep": ["a", "b\u0000c"]}]},
    ],
)
async def test_processor_rejects_nul_character_in_nested_keys_and_lists(payload_override: dict):
    repo = AsyncMock()
    logger, stream = _make_json_logger(f"test.processor.nul.{hash(str(payload_override))}")
    processor = MessageProcessor(repository=repo, logger=logger)

    raw = json.dumps(_valid_payload_dict(payload=payload_override)).encode("utf-8")
    result = await processor.process_message("dsm/prod/app/interacao/tela", raw)

    assert result == ProcessingStatus.DISCARDED
    repo.insert_event.assert_not_awaited()
    log_entry = json.loads(stream.getvalue().strip())
    assert "NUL" in log_entry["error"]


async def test_processor_preserves_unicode_payload_and_deduplicates_sequence():
    seen_keys: set[tuple[str, datetime]] = set()
    repo = AsyncMock()

    async def _idempotent_insert(event: TelemetryEvent) -> bool:
        key = (event.event_id, event.timestamp)
        if key in seen_keys:
            return False
        seen_keys.add(key)
        return True

    repo.insert_event.side_effect = _idempotent_insert
    logger, stream = _make_json_logger("test.processor.dedup_sequence")
    processor = MessageProcessor(repository=repo, logger=logger)

    unicode_event = _valid_payload_dict(
        timestamp="2026-11-21T18:00:00Z",
        payload={"screen_name": "graduação", "note": "Análise e Desenvolvimento — café"},
    )
    equivalent_offset_event = _valid_payload_dict(
        timestamp="2026-11-21T15:00:00-03:00",
        payload=unicode_event["payload"],
    )
    different_ts_same_id = _valid_payload_dict(
        timestamp="2026-11-21T18:05:00Z",
    )

    raw_first = json.dumps(unicode_event, ensure_ascii=False).encode("utf-8")
    raw_offset_dup = json.dumps(equivalent_offset_event, ensure_ascii=False).encode("utf-8")
    raw_different_ts = json.dumps(different_ts_same_id).encode("utf-8")

    first = await processor.process_message("dsm/prod/app/interacao/tela", raw_first)
    duplicate = await processor.process_message("dsm/prod/app/interacao/tela", raw_first)
    offset_duplicate = await processor.process_message(
        "dsm/prod/app/interacao/tela", raw_offset_dup
    )
    distinct_ts = await processor.process_message(
        "dsm/prod/app/interacao/tela", raw_different_ts
    )

    assert [first, duplicate, offset_duplicate, distinct_ts] == [
        ProcessingStatus.PERSISTED,
        ProcessingStatus.DUPLICATE_IGNORED,
        ProcessingStatus.DUPLICATE_IGNORED,
        ProcessingStatus.PERSISTED,
    ]
    assert repo.insert_event.await_args_list[0].args[0].payload == unicode_event["payload"]
    assert len(seen_keys) == 2
    events = [json.loads(line)["event"] for line in stream.getvalue().strip().splitlines()]
    assert events == [
        "event_persisted",
        "event_duplicate_ignored",
        "event_duplicate_ignored",
        "event_persisted",
    ]


async def test_processor_recovers_after_transient_database_outage():
    repo = AsyncMock()
    repo.insert_event.side_effect = [
        TimeoutError("db timeout"),
        asyncpg.ConnectionDoesNotExistError("connection reset"),
        True,
    ]
    logger, stream = _make_json_logger("test.processor.db_recovery")
    processor = MessageProcessor(repository=repo, logger=logger)

    raw = json.dumps(_valid_payload_dict()).encode("utf-8")
    results = [
        await processor.process_message("dsm/prod/app/interacao/tela", raw),
        await processor.process_message("dsm/prod/app/interacao/tela", raw),
        await processor.process_message("dsm/prod/app/interacao/tela", raw),
    ]

    assert results == [
        ProcessingStatus.PERSISTENCE_ERROR,
        ProcessingStatus.PERSISTENCE_ERROR,
        ProcessingStatus.PERSISTED,
    ]
    events = [json.loads(line)["event"] for line in stream.getvalue().strip().splitlines()]
    assert events == ["persistence_failed", "persistence_failed", "event_persisted"]


async def test_processor_handles_concurrent_mixed_messages():
    seen_ids: set[str] = set()
    fail_id = str(uuid.uuid4())
    dup_id = str(uuid.uuid4())
    ok_ids = [str(uuid.uuid4()) for _ in range(5)]

    repo = AsyncMock()

    async def _concurrent_insert(event: TelemetryEvent) -> bool:
        await asyncio.sleep(0.005)
        if event.event_id == fail_id:
            raise TimeoutError("transient lock timeout")
        if event.event_id in seen_ids:
            return False
        seen_ids.add(event.event_id)
        return True

    repo.insert_event.side_effect = _concurrent_insert
    logger, stream = _make_json_logger("test.processor.concurrent")
    processor = MessageProcessor(repository=repo, logger=logger)

    tasks = [
        *[
            processor.process_message(
                "dsm/prod/app/interacao/tela",
                json.dumps(_valid_payload_dict(event_id=eid)).encode("utf-8"),
            )
            for eid in ok_ids
        ],
        processor.process_message(
            "dsm/prod/app/interacao/tela",
            json.dumps(_valid_payload_dict(event_id=dup_id)).encode("utf-8"),
        ),
        processor.process_message(
            "dsm/prod/app/interacao/tela",
            json.dumps(_valid_payload_dict(event_id=dup_id)).encode("utf-8"),
        ),
        processor.process_message(
            "dsm/prod/app/interacao/tela",
            json.dumps(_valid_payload_dict(event_id=fail_id)).encode("utf-8"),
        ),
        processor.process_message("dsm/prod/app/interacao/tela", b"{malformed"),
        processor.process_message("dsm/prod/totem/sensor/status", b'{"status":"online"}'),
    ]

    statuses = await asyncio.gather(*tasks)

    assert statuses.count(ProcessingStatus.PERSISTED) == len(ok_ids) + 1
    assert statuses.count(ProcessingStatus.DUPLICATE_IGNORED) == 1
    assert statuses.count(ProcessingStatus.PERSISTENCE_ERROR) == 1
    assert statuses.count(ProcessingStatus.DISCARDED) == 1
    assert statuses.count(ProcessingStatus.STATUS_RECORDED) == 1

    log_entries = [json.loads(line) for line in stream.getvalue().strip().splitlines()]
    assert len(log_entries) == len(tasks)
    assert all("event" in entry and "timestamp" in entry for entry in log_entries)
