from __future__ import annotations

import json
from collections.abc import Mapping
from dataclasses import dataclass
from datetime import datetime
from typing import Any, Protocol
from uuid import UUID

import asyncpg

from gateway.errors import AppError


@dataclass(frozen=True)
class ContactMessageCreatedRecord:
    id: UUID
    created_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> ContactMessageCreatedRecord:
        return cls(
            id=row["id"],
            created_at=row["created_at"],
        )


class ContactMessagesRepositoryProtocol(Protocol):
    async def create_contact_message(
        self,
        *,
        session_id: UUID | None,
        sender_name: str | None,
        sender_email: str | None,
        subject: str,
        message: str,
    ) -> ContactMessageCreatedRecord: ...


class ContactMessagesRepository:
    def __init__(self, pool: asyncpg.Pool) -> None:
        self._pool = pool

    async def create_contact_message(
        self,
        *,
        session_id: UUID | None,
        sender_name: str | None,
        sender_email: str | None,
        subject: str,
        message: str,
    ) -> ContactMessageCreatedRecord:
        row = await self._pool.fetchrow(
            "INSERT INTO contact_messages "
            "(session_id, sender_name, sender_email, subject, message) "
            "VALUES ($1, $2, $3, $4, $5) "
            "RETURNING id, created_at",
            session_id,
            sender_name,
            sender_email,
            subject,
            message,
        )
        assert row is not None
        return ContactMessageCreatedRecord.from_row(row)


@dataclass(frozen=True)
class QuizOptionWeightRecord:
    id: UUID
    question_id: UUID
    weight_frontend_mobile: int
    weight_backend_dados: int
    weight_infra_iot: int
    weight_fullstack: int

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> QuizOptionWeightRecord:
        return cls(
            id=row["id"],
            question_id=row["question_id"],
            weight_frontend_mobile=int(row["weight_frontend_mobile"]),
            weight_backend_dados=int(row["weight_backend_dados"]),
            weight_infra_iot=int(row["weight_infra_iot"]),
            weight_fullstack=int(row["weight_fullstack"]),
        )


@dataclass(frozen=True)
class QuizSubmissionCreatedRecord:
    id: UUID
    submitted_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> QuizSubmissionCreatedRecord:
        return cls(
            id=row["id"],
            submitted_at=row["submitted_at"],
        )


class QuizRepositoryProtocol(Protocol):
    async def list_published_question_ids(self) -> list[UUID]: ...
    async def list_options_for_questions(
        self, question_ids: list[UUID]
    ) -> list[QuizOptionWeightRecord]: ...
    async def create_submission(
        self,
        *,
        session_id: UUID,
        answers: list[dict[str, str]],
        scores: dict[str, int],
        percentages: dict[str, float],
        dominant_profile: str,
    ) -> QuizSubmissionCreatedRecord: ...


class QuizRepository:
    def __init__(self, pool: asyncpg.Pool) -> None:
        self._pool = pool

    async def list_published_question_ids(self) -> list[UUID]:
        rows = await self._pool.fetch(
            "SELECT id FROM quiz_questions "
            "WHERE status = 'publicado' "
            "ORDER BY display_order ASC, id ASC"
        )
        return [row["id"] for row in rows]

    async def list_options_for_questions(
        self, question_ids: list[UUID]
    ) -> list[QuizOptionWeightRecord]:
        if not question_ids:
            return []
        rows = await self._pool.fetch(
            "SELECT id, question_id, weight_frontend_mobile, weight_backend_dados, "
            "weight_infra_iot, weight_fullstack "
            "FROM quiz_options "
            "WHERE question_id = ANY($1::uuid[])",
            question_ids,
        )
        return [QuizOptionWeightRecord.from_row(row) for row in rows]

    async def create_submission(
        self,
        *,
        session_id: UUID,
        answers: list[dict[str, str]],
        scores: dict[str, int],
        percentages: dict[str, float],
        dominant_profile: str,
    ) -> QuizSubmissionCreatedRecord:
        row = await self._pool.fetchrow(
            "INSERT INTO quiz_submissions "
            "(session_id, answers, scores, percentages, dominant_profile) "
            "VALUES ($1, $2::jsonb, $3::jsonb, $4::jsonb, $5) "
            "RETURNING id, submitted_at",
            session_id,
            json.dumps(answers),
            json.dumps(scores),
            json.dumps(percentages),
            dominant_profile,
        )
        assert row is not None
        return QuizSubmissionCreatedRecord.from_row(row)


@dataclass(frozen=True)
class EventForCheckinRecord:
    id: UUID
    status: str
    starts_at: datetime
    ends_at: datetime
    qr_token: str
    latitude: float | None
    longitude: float | None

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> EventForCheckinRecord:
        return cls(
            id=row["id"],
            status=row["status"],
            starts_at=row["starts_at"],
            ends_at=row["ends_at"],
            qr_token=row["qr_token"],
            latitude=float(row["latitude"]) if row["latitude"] is not None else None,
            longitude=float(row["longitude"]) if row["longitude"] is not None else None,
        )


@dataclass(frozen=True)
class EventCheckinCreatedRecord:
    id: UUID
    event_id: UUID
    session_id: UUID
    method: str
    distance_meters: float | None
    checked_in_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> EventCheckinCreatedRecord:
        return cls(
            id=row["id"],
            event_id=row["event_id"],
            session_id=row["session_id"],
            method=row["method"],
            distance_meters=(
                float(row["distance_meters"])
                if row["distance_meters"] is not None
                else None
            ),
            checked_in_at=row["checked_in_at"],
        )


class EventCheckinsRepositoryProtocol(Protocol):
    async def get_event_for_checkin(
        self, event_id: UUID
    ) -> EventForCheckinRecord | None: ...
    async def create_checkin(
        self,
        *,
        event_id: UUID,
        session_id: UUID,
        method: str,
        latitude: float | None,
        longitude: float | None,
        distance_meters: float | None,
        checked_in_at: datetime,
    ) -> EventCheckinCreatedRecord: ...


class EventCheckinsRepository:
    def __init__(self, pool: asyncpg.Pool) -> None:
        self._pool = pool

    async def get_event_for_checkin(
        self, event_id: UUID
    ) -> EventForCheckinRecord | None:
        row = await self._pool.fetchrow(
            "SELECT id, status, starts_at, ends_at, qr_token, latitude, longitude "
            "FROM events WHERE id = $1",
            event_id,
        )
        return EventForCheckinRecord.from_row(row) if row is not None else None

    async def create_checkin(
        self,
        *,
        event_id: UUID,
        session_id: UUID,
        method: str,
        latitude: float | None,
        longitude: float | None,
        distance_meters: float | None,
        checked_in_at: datetime,
    ) -> EventCheckinCreatedRecord:
        try:
            row = await self._pool.fetchrow(
                "INSERT INTO event_checkins "
                "(event_id, session_id, method, latitude, longitude, "
                "distance_meters, checked_in_at) "
                "VALUES ($1, $2, $3, $4, $5, $6, $7) "
                "RETURNING id, event_id, session_id, method, distance_meters, checked_in_at",
                event_id,
                session_id,
                method,
                latitude,
                longitude,
                distance_meters,
                checked_in_at,
            )
        except asyncpg.UniqueViolationError as exc:
            raise AppError(
                status_code=409,
                code="duplicate_checkin",
                message="Presença já registrada para esta sessão neste evento.",
            ) from exc
        except asyncpg.ForeignKeyViolationError as exc:
            raise AppError(
                status_code=404,
                code="resource_not_found",
                message="Evento não encontrado.",
            ) from exc
        assert row is not None
        return EventCheckinCreatedRecord.from_row(row)


def _decode_json_object(value: Any) -> dict[str, Any]:
    if isinstance(value, str):
        parsed = json.loads(value)
        return dict(parsed) if isinstance(parsed, dict) else {}
    if isinstance(value, Mapping):
        return dict(value)
    return {}


def _parse_command_count(status_tag: str) -> int:
    parts = status_tag.split()
    return int(parts[-1]) if parts and parts[-1].isdigit() else 0


@dataclass(frozen=True)
class SessionTelemetryEventRecord:
    event_id: UUID
    timestamp: datetime
    source: str
    category: str
    payload: dict[str, Any]

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> SessionTelemetryEventRecord:
        return cls(
            event_id=row["event_id"],
            timestamp=row["timestamp"],
            source=row["source"],
            category=row["category"],
            payload=_decode_json_object(row["payload"]),
        )


@dataclass(frozen=True)
class SessionEventCheckinRecord:
    checkin_id: UUID
    event_id: UUID
    event_title: str
    method: str
    checked_in_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> SessionEventCheckinRecord:
        return cls(
            checkin_id=row["checkin_id"],
            event_id=row["event_id"],
            event_title=row["event_title"],
            method=row["method"],
            checked_in_at=row["checked_in_at"],
        )


@dataclass(frozen=True)
class SessionQuizSubmissionRecord:
    submission_id: UUID
    dominant_profile: str
    percentages: dict[str, float]
    submitted_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> SessionQuizSubmissionRecord:
        raw_percentages = _decode_json_object(row["percentages"])
        return cls(
            submission_id=row["submission_id"],
            dominant_profile=row["dominant_profile"],
            percentages={str(k): float(v) for k, v in raw_percentages.items()},
            submitted_at=row["submitted_at"],
        )


@dataclass(frozen=True)
class SessionHistoryRecord:
    telemetry_events: list[SessionTelemetryEventRecord]
    event_checkins: list[SessionEventCheckinRecord]
    quiz_submissions: list[SessionQuizSubmissionRecord]


@dataclass(frozen=True)
class SessionDeletionResultRecord:
    telemetry_events: int
    event_checkins: int
    quiz_submissions: int
    unlinked_contact_messages: int


class SessionsRepositoryProtocol(Protocol):
    async def get_session_history(
        self, session_id: UUID, *, limit: int = 50
    ) -> SessionHistoryRecord: ...
    async def delete_session_data(
        self, session_id: UUID
    ) -> SessionDeletionResultRecord: ...


class SessionsRepository:
    def __init__(self, pool: asyncpg.Pool) -> None:
        self._pool = pool

    async def get_session_history(
        self, session_id: UUID, *, limit: int = 50
    ) -> SessionHistoryRecord:
        telemetry_rows = await self._pool.fetch(
            "SELECT event_id, timestamp, source, category, payload "
            "FROM telemetry_events "
            "WHERE session_id = $1 "
            "ORDER BY timestamp DESC, event_id ASC "
            "LIMIT $2",
            session_id,
            limit,
        )
        checkin_rows = await self._pool.fetch(
            "SELECT ec.id AS checkin_id, ec.event_id, e.title AS event_title, "
            "ec.method, ec.checked_in_at "
            "FROM event_checkins ec "
            "INNER JOIN events e ON e.id = ec.event_id "
            "WHERE ec.session_id = $1 "
            "ORDER BY ec.checked_in_at DESC, ec.id ASC "
            "LIMIT $2",
            session_id,
            limit,
        )
        quiz_rows = await self._pool.fetch(
            "SELECT id AS submission_id, dominant_profile, percentages, submitted_at "
            "FROM quiz_submissions "
            "WHERE session_id = $1 "
            "ORDER BY submitted_at DESC, id ASC "
            "LIMIT $2",
            session_id,
            limit,
        )
        return SessionHistoryRecord(
            telemetry_events=[
                SessionTelemetryEventRecord.from_row(row) for row in telemetry_rows
            ],
            event_checkins=[
                SessionEventCheckinRecord.from_row(row) for row in checkin_rows
            ],
            quiz_submissions=[
                SessionQuizSubmissionRecord.from_row(row) for row in quiz_rows
            ],
        )

    async def delete_session_data(
        self, session_id: UUID
    ) -> SessionDeletionResultRecord:
        async with self._pool.acquire() as conn, conn.transaction():
            telemetry_tag = await conn.execute(
                "DELETE FROM telemetry_events WHERE session_id = $1",
                session_id,
            )
            checkins_tag = await conn.execute(
                "DELETE FROM event_checkins WHERE session_id = $1",
                session_id,
            )
            quizzes_tag = await conn.execute(
                "DELETE FROM quiz_submissions WHERE session_id = $1",
                session_id,
            )
            contacts_tag = await conn.execute(
                "UPDATE contact_messages SET session_id = NULL WHERE session_id = $1",
                session_id,
            )

        return SessionDeletionResultRecord(
            telemetry_events=_parse_command_count(telemetry_tag),
            event_checkins=_parse_command_count(checkins_tag),
            quiz_submissions=_parse_command_count(quizzes_tag),
            unlinked_contact_messages=_parse_command_count(contacts_tag),
        )
