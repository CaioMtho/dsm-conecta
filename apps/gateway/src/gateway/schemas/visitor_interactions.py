from __future__ import annotations

from datetime import datetime
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator

from gateway.services.quiz_profiles import QUIZ_DISCLAIMER, QuizProfileKey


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


class QuizAnswerIn(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "question_id": "550e8400-e29b-41d4-a716-446655440010",
                "option_id": "550e8400-e29b-41d4-a716-446655440020",
            }
        }
    )

    question_id: UUID
    option_id: UUID


class QuizSubmissionCreate(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "session_id": "550e8400-e29b-41d4-a716-446655440000",
                "answers": [
                    {
                        "question_id": "550e8400-e29b-41d4-a716-446655440010",
                        "option_id": "550e8400-e29b-41d4-a716-446655440020",
                    }
                ],
            }
        }
    )

    session_id: UUID
    answers: list[QuizAnswerIn]


class QuizSubmissionResponse(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "submission_id": "550e8400-e29b-41d4-a716-446655440030",
                "session_id": "550e8400-e29b-41d4-a716-446655440000",
                "dominant_profile": "fullstack",
                "profile_title": "Desenvolvimento Full-Stack Multiplataforma",
                "profile_description": (
                    "Perfil equilibrado entre interface, back-end, dados e "
                    "integração distribuída."
                ),
                "scores": {
                    "frontend_mobile": 4,
                    "backend_dados": 4,
                    "infra_iot": 2,
                    "fullstack": 6,
                },
                "percentages": {
                    "frontend_mobile": 25.0,
                    "backend_dados": 25.0,
                    "infra_iot": 12.5,
                    "fullstack": 37.5,
                },
                "disclaimer": QUIZ_DISCLAIMER,
                "submitted_at": "2026-11-22T18:00:00Z",
            }
        }
    )

    submission_id: UUID
    session_id: UUID
    dominant_profile: QuizProfileKey
    profile_title: str
    profile_description: str
    scores: dict[QuizProfileKey, int]
    percentages: dict[QuizProfileKey, float]
    disclaimer: str
    submitted_at: datetime


CheckinMethod = Literal["qr_code", "geolocation"]


class QrCodeCheckinRequest(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "session_id": "550e8400-e29b-41d4-a716-446655440000",
                "method": "qr_code",
                "qr_token": "DSM-2026-FEIRA-01",
            }
        }
    )

    session_id: UUID
    method: Literal["qr_code"]
    qr_token: str = Field(min_length=1, max_length=256)


class GeolocationCheckinRequest(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "session_id": "550e8400-e29b-41d4-a716-446655440000",
                "method": "geolocation",
                "latitude": -23.66,
                "longitude": -46.73,
            }
        }
    )

    session_id: UUID
    method: Literal["geolocation"]
    latitude: float = Field(ge=-90.0, le=90.0, allow_inf_nan=False)
    longitude: float = Field(ge=-180.0, le=180.0, allow_inf_nan=False)


EventCheckinRequest = Annotated[
    QrCodeCheckinRequest | GeolocationCheckinRequest,
    Field(discriminator="method"),
]


class EventCheckinResponse(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "checkin_id": "550e8400-e29b-41d4-a716-446655440040",
                "event_id": "550e8400-e29b-41d4-a716-446655440050",
                "session_id": "550e8400-e29b-41d4-a716-446655440000",
                "method": "geolocation",
                "distance_meters": 42.3,
                "checked_in_at": "2026-11-22T18:00:00Z",
            }
        }
    )

    checkin_id: UUID
    event_id: UUID
    session_id: UUID
    method: CheckinMethod
    distance_meters: float | None = None
    checked_in_at: datetime
