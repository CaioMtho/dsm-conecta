from __future__ import annotations

import json
from datetime import UTC, datetime
from typing import Self
from uuid import uuid4

import asyncpg
import pytest
from gateway.errors import AppError
from gateway.repositories.visitor_interactions_repo import (
    ContactMessagesRepository,
    EventCheckinsRepository,
    QuizRepository,
    SessionsRepository,
)


class _FakeTransaction:
    def __init__(self, events: list[str]) -> None:
        self._events = events

    async def __aenter__(self) -> Self:
        self._events.append("tx_begin")
        return self

    async def __aexit__(self, exc_type, exc, tb) -> None:
        self._events.append("tx_rollback" if exc_type else "tx_commit")


class _FakeConnection:
    def __init__(self, execute_results: list[str]) -> None:
        self.execute_results = list(execute_results)
        self.executed: list[tuple[str, tuple]] = []
        self.tx_events: list[str] = []

    def transaction(self) -> _FakeTransaction:
        return _FakeTransaction(self.tx_events)

    async def execute(self, query: str, *args) -> str:
        self.executed.append((query, args))
        return self.execute_results.pop(0)


class _AcquireContext:
    def __init__(self, conn: _FakeConnection) -> None:
        self._conn = conn

    async def __aenter__(self) -> _FakeConnection:
        return self._conn

    async def __aexit__(self, exc_type, exc, tb) -> None:
        return None


class StubVisitorPool:
    def __init__(self) -> None:
        self.fetchrow_results: list = []
        self.fetch_results: list = []
        self.calls: list[tuple[str, str, tuple]] = []
        self.raise_on_fetchrow: Exception | None = None
        self.conn: _FakeConnection | None = None

    async def fetchrow(self, query: str, *args):
        self.calls.append(("fetchrow", query, args))
        if self.raise_on_fetchrow is not None:
            raise self.raise_on_fetchrow
        return self.fetchrow_results.pop(0) if self.fetchrow_results else None

    async def fetch(self, query: str, *args):
        self.calls.append(("fetch", query, args))
        return self.fetch_results.pop(0) if self.fetch_results else []

    def acquire(self) -> _AcquireContext:
        assert self.conn is not None
        return _AcquireContext(self.conn)


async def test_contact_messages_repository_insert():
    pool = StubVisitorPool()
    repo = ContactMessagesRepository(pool)  # type: ignore[arg-type]
    now = datetime.now(UTC)
    row_id = uuid4()
    session_id = uuid4()
    pool.fetchrow_results.append({"id": row_id, "created_at": now})

    created = await repo.create_contact_message(
        session_id=session_id,
        sender_name="Ana",
        sender_email="ana@example.com",
        subject="Dúvida",
        message="Mensagem completa para teste.",
    )
    assert created.id == row_id
    assert created.created_at == now
    assert "INSERT INTO contact_messages" in pool.calls[0][1]
    assert pool.calls[0][2][0] == session_id


async def test_quiz_repository_queries_and_jsonb_insert():
    pool = StubVisitorPool()
    repo = QuizRepository(pool)  # type: ignore[arg-type]
    q1 = uuid4()
    o1 = uuid4()
    sub_id = uuid4()
    session_id = uuid4()
    now = datetime.now(UTC)

    pool.fetch_results.append([{"id": q1}])
    qids = await repo.list_published_question_ids()
    assert qids == [q1]

    assert await repo.list_options_for_questions([]) == []

    pool.fetch_results.append(
        [
            {
                "id": o1,
                "question_id": q1,
                "weight_frontend_mobile": 1,
                "weight_backend_dados": 2,
                "weight_infra_iot": 3,
                "weight_fullstack": 4,
            }
        ]
    )
    options = await repo.list_options_for_questions([q1])
    assert len(options) == 1
    assert options[0].weight_fullstack == 4

    pool.fetchrow_results.append({"id": sub_id, "submitted_at": now})
    created = await repo.create_submission(
        session_id=session_id,
        answers=[{"question_id": str(q1), "option_id": str(o1)}],
        scores={
            "frontend_mobile": 1,
            "backend_dados": 2,
            "infra_iot": 3,
            "fullstack": 4,
        },
        percentages={
            "frontend_mobile": 10.0,
            "backend_dados": 20.0,
            "infra_iot": 30.0,
            "fullstack": 40.0,
        },
        dominant_profile="fullstack",
    )
    assert created.id == sub_id
    assert json.loads(pool.calls[-1][2][1]) == [
        {"question_id": str(q1), "option_id": str(o1)}
    ]


async def test_event_checkins_repository_lookup_insert_and_unique_violation():
    pool = StubVisitorPool()
    repo = EventCheckinsRepository(pool)  # type: ignore[arg-type]
    event_id = uuid4()
    session_id = uuid4()
    checkin_id = uuid4()
    now = datetime.now(UTC)

    pool.fetchrow_results.append(None)
    assert await repo.get_event_for_checkin(event_id) is None

    pool.fetchrow_results.append(
        {
            "id": event_id,
            "status": "publicado",
            "starts_at": now,
            "ends_at": now,
            "qr_token": "QR-1",
            "latitude": -23.66,
            "longitude": -46.73,
        }
    )
    event = await repo.get_event_for_checkin(event_id)
    assert event is not None
    assert event.qr_token == "QR-1"

    pool.fetchrow_results.append(
        {
            "id": checkin_id,
            "event_id": event_id,
            "session_id": session_id,
            "method": "geolocation",
            "distance_meters": 12.5,
            "checked_in_at": now,
        }
    )
    created = await repo.create_checkin(
        event_id=event_id,
        session_id=session_id,
        method="geolocation",
        latitude=-23.66,
        longitude=-46.73,
        distance_meters=12.5,
        checked_in_at=now,
    )
    assert created.id == checkin_id
    assert created.distance_meters == 12.5

    pool.raise_on_fetchrow = asyncpg.UniqueViolationError("duplicate key")
    with pytest.raises(AppError) as exc_info:
        await repo.create_checkin(
            event_id=event_id,
            session_id=session_id,
            method="qr_code",
            latitude=None,
            longitude=None,
            distance_meters=None,
            checked_in_at=now,
        )
    assert exc_info.value.status_code == 409
    assert exc_info.value.code == "duplicate_checkin"

    pool.raise_on_fetchrow = asyncpg.ForeignKeyViolationError("foreign key violation")
    with pytest.raises(AppError) as fk_exc_info:
        await repo.create_checkin(
            event_id=event_id,
            session_id=session_id,
            method="qr_code",
            latitude=None,
            longitude=None,
            distance_meters=None,
            checked_in_at=now,
        )
    assert fk_exc_info.value.status_code == 404
    assert fk_exc_info.value.code == "resource_not_found"
    assert fk_exc_info.value.message == "Evento não encontrado."


async def test_sessions_repository_history_decodes_jsonb_and_deletes_in_single_transaction():
    pool = StubVisitorPool()
    repo = SessionsRepository(pool)  # type: ignore[arg-type]
    session_id = uuid4()
    now = datetime.now(UTC)

    pool.fetch_results.extend(
        [
            [
                {
                    "event_id": uuid4(),
                    "timestamp": now,
                    "source": "app",
                    "category": "quiz",
                    "payload": json.dumps({"screen": "quiz"}),
                }
            ],
            [
                {
                    "checkin_id": uuid4(),
                    "event_id": uuid4(),
                    "event_title": "Workshop DSM",
                    "method": "qr_code",
                    "checked_in_at": now,
                }
            ],
            [
                {
                    "submission_id": uuid4(),
                    "dominant_profile": "backend_dados",
                    "percentages": json.dumps(
                        {
                            "frontend_mobile": 10.0,
                            "backend_dados": 60.0,
                            "infra_iot": 20.0,
                            "fullstack": 10.0,
                        }
                    ),
                    "submitted_at": now,
                }
            ],
        ]
    )

    history = await repo.get_session_history(session_id, limit=25)
    assert history.telemetry_events[0].payload == {"screen": "quiz"}
    assert history.event_checkins[0].event_title == "Workshop DSM"
    assert history.quiz_submissions[0].percentages["backend_dados"] == 60.0

    pool.conn = _FakeConnection(["DELETE 12", "DELETE 1", "DELETE 2", "UPDATE 3"])
    deleted = await repo.delete_session_data(session_id)
    assert deleted.telemetry_events == 12
    assert deleted.event_checkins == 1
    assert deleted.quiz_submissions == 2
    assert deleted.unlinked_contact_messages == 3
    assert pool.conn.tx_events == ["tx_begin", "tx_commit"]
    assert [q.strip() for q, _ in pool.conn.executed] == [
        "DELETE FROM telemetry_events WHERE session_id = $1",
        "DELETE FROM event_checkins WHERE session_id = $1",
        "DELETE FROM quiz_submissions WHERE session_id = $1",
        "UPDATE contact_messages SET session_id = NULL WHERE session_id = $1",
    ]
    assert all(args == (session_id,) for _, args in pool.conn.executed)
