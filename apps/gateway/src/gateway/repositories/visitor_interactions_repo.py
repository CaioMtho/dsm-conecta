from __future__ import annotations

import json
from collections.abc import Mapping
from dataclasses import dataclass
from datetime import datetime
from typing import Any, Protocol
from uuid import UUID

import asyncpg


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
