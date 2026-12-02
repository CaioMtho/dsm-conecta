from __future__ import annotations

from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator

UserRole = Literal["coordenador", "editor"]


class LoginRequest(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "email": "coordenacao@fatec.sp.gov.br",
                "password": "Admin@DSM2026",
            }
        }
    )

    email: EmailStr
    password: str = Field(min_length=1, max_length=128)


class AdminUserOut(BaseModel):
    model_config = ConfigDict(
        from_attributes=True,
        json_schema_extra={
            "example": {
                "id": "550e8400-e29b-41d4-a716-446655440000",
                "email": "coordenacao@fatec.sp.gov.br",
                "name": "Coordenação DSM",
                "role": "coordenador",
                "is_active": True,
                "created_at": "2026-11-22T20:00:00Z",
                "updated_at": "2026-11-22T20:00:00Z",
            }
        },
    )

    id: UUID
    email: EmailStr
    name: str
    role: UserRole
    is_active: bool
    created_at: datetime | None = None
    updated_at: datetime | None = None


class TokenResponse(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "access_token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
                "token_type": "bearer",
                "expires_in": 3600,
                "user": {
                    "id": "550e8400-e29b-41d4-a716-446655440000",
                    "email": "coordenacao@fatec.sp.gov.br",
                    "name": "Coordenação DSM",
                    "role": "coordenador",
                    "is_active": True,
                    "created_at": "2026-11-22T20:00:00Z",
                    "updated_at": "2026-11-22T20:00:00Z",
                },
            }
        }
    )

    access_token: str
    token_type: Literal["bearer"] = "bearer"
    expires_in: int = Field(gt=0)
    user: AdminUserOut


class AdminUserCreate(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "email": "editor@fatec.sp.gov.br",
                "name": "Editor DSM",
                "password": "Editor@Password2026",
                "role": "editor",
            }
        }
    )

    email: EmailStr
    name: str = Field(min_length=2, max_length=120)
    password: str = Field(min_length=8, max_length=128)
    role: UserRole

    @field_validator("name", mode="before")
    @classmethod
    def _strip_name(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip()
        return value

    @field_validator("password")
    @classmethod
    def _reject_blank_password(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("A senha não pode conter apenas espaços em branco.")
        return value


class AdminUserUpdate(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "name": "Editor Atualizado",
                "role": "coordenador",
                "is_active": True,
            }
        }
    )

    name: str | None = Field(default=None, min_length=2, max_length=120)
    role: UserRole | None = None
    is_active: bool | None = None
    password: str | None = Field(default=None, min_length=8, max_length=128)

    @field_validator("name", mode="before")
    @classmethod
    def _strip_name(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip()
        return value

    @field_validator("password")
    @classmethod
    def _reject_blank_password(cls, value: str | None) -> str | None:
        if value is not None and not value.strip():
            raise ValueError("A senha não pode conter apenas espaços em branco.")
        return value
