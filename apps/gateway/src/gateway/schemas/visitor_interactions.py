from __future__ import annotations

from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator


class ContactMessageCreate(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "session_id": "550e8400-e29b-41d4-a716-446655440000",
                "sender_name": "Visitante DSM",
                "sender_email": "visitante@example.com",
                "subject": "Dúvida sobre o vestibular",
                "message": "Quais são os turnos disponíveis para o curso de DSM?",
            }
        }
    )

    session_id: UUID | None = None
    sender_name: str | None = Field(default=None, max_length=120)
    sender_email: EmailStr | None = None
    subject: str = Field(min_length=3, max_length=150)
    message: str = Field(min_length=10, max_length=2000)

    @field_validator("sender_name", mode="before")
    @classmethod
    def _normalize_optional_name(cls, value: object) -> object:
        if isinstance(value, str):
            stripped = value.strip()
            return stripped or None
        return value

    @field_validator("subject", "message", mode="before")
    @classmethod
    def _strip_required_text(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip()
        return value


class ContactMessageCreatedResponse(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "id": "550e8400-e29b-41d4-a716-446655440001",
                "created_at": "2026-11-22T18:00:00Z",
                "status": "received",
            }
        }
    )

    id: UUID
    created_at: datetime
    status: Literal["received"] = "received"
