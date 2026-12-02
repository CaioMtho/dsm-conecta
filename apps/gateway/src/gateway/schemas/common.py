from __future__ import annotations

from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field


class ErrorDetail(BaseModel):
    code: str
    message: str
    details: Any | None = None


class ErrorResponse(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "error": {
                    "code": "invalid_credentials",
                    "message": "Credenciais inválidas.",
                    "details": None,
                }
            }
        }
    )

    error: ErrorDetail


class PaginatedResponse[T](BaseModel):
    items: list[T]
    total: int = Field(ge=0)
    limit: int = Field(ge=1)
    offset: int = Field(ge=0)


class RootStatusResponse(BaseModel):
    model_config = ConfigDict(json_schema_extra={"example": {"status": "ok"}})

    status: Literal["ok"] = "ok"


class HealthResponse(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "status": "ok",
                "database": "up",
                "mqtt": "disabled",
            }
        }
    )

    status: Literal["ok", "degraded"]
    database: Literal["up", "down"]
    mqtt: Literal["up", "down", "disabled"]
