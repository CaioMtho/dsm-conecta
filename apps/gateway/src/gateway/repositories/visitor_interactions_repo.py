from __future__ import annotations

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
