from __future__ import annotations

import logging
from typing import Any

from fastapi import FastAPI, Request
from fastapi.encoders import jsonable_encoder
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

logger = logging.getLogger("gateway.errors")

_STATUS_TO_CODE: dict[int, tuple[str, str]] = {
    400: ("bad_request", "Requisição inválida."),
    401: ("token_invalid", "Autenticação necessária."),
    403: ("insufficient_permissions", "Acesso negado."),
    404: ("resource_not_found", "Recurso não encontrado."),
    405: ("method_not_allowed", "Método HTTP não permitido."),
    409: ("conflict", "Conflito ao processar a requisição."),
    422: ("validation_error", "Erro de validação nos dados enviados."),
    503: ("service_unavailable", "Serviço temporariamente indisponível."),
}

_STARLETTE_DEFAULT_MESSAGES = frozenset({"Not Found", "Method Not Allowed"})
_SENSITIVE_FIELD_NAMES = frozenset({"password", "jwt_secret", "admin_initial_password"})


class AppError(Exception):
    def __init__(
        self,
        *,
        status_code: int,
        code: str,
        message: str,
        details: Any = None,
        headers: dict[str, str] | None = None,
    ) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.code = code
        self.message = message
        self.details = details
        self.headers = headers


def error_response(
    *,
    status_code: int,
    code: str,
    message: str,
    details: Any = None,
    headers: dict[str, str] | None = None,
) -> JSONResponse:
    return JSONResponse(
        status_code=status_code,
        content={
            "error": {
                "code": code,
                "message": message,
                "details": details,
            }
        },
        headers=headers,
    )


def _redact_sensitive_mapping(value: Any) -> Any:
    if isinstance(value, dict):
        return {
            key: _redact_sensitive_mapping(val)
            for key, val in value.items()
            if str(key).lower() not in _SENSITIVE_FIELD_NAMES
        }
    if isinstance(value, list):
        return [_redact_sensitive_mapping(item) for item in value]
    return value


def _sanitize_validation_errors(errors: Any) -> list[dict[str, Any]]:
    encoded: list[dict[str, Any]] = jsonable_encoder(errors)
    sanitized: list[dict[str, Any]] = []
    for item in encoded:
        entry = dict(item)
        loc = entry.get("loc") or ()
        if any(str(part).lower() in _SENSITIVE_FIELD_NAMES for part in loc):
            entry.pop("input", None)
        elif "input" in entry:
            entry["input"] = _redact_sensitive_mapping(entry["input"])
        sanitized.append(entry)
    return sanitized


def register_exception_handlers(app: FastAPI) -> None:
    @app.exception_handler(AppError)
    async def handle_app_error(_request: Request, exc: AppError) -> JSONResponse:
        return error_response(
            status_code=exc.status_code,
            code=exc.code,
            message=exc.message,
            details=exc.details,
            headers=exc.headers,
        )

    @app.exception_handler(RequestValidationError)
    async def handle_validation_error(
        _request: Request, exc: RequestValidationError
    ) -> JSONResponse:
        return error_response(
            status_code=422,
            code="validation_error",
            message="Erro de validação nos dados enviados.",
            details=_sanitize_validation_errors(exc.errors()),
        )

    @app.exception_handler(StarletteHTTPException)
    async def handle_http_exception(
        _request: Request, exc: StarletteHTTPException
    ) -> JSONResponse:
        code, default_message = _STATUS_TO_CODE.get(
            exc.status_code,
            ("http_error", "Erro ao processar a requisição."),
        )
        if (
            isinstance(exc.detail, str)
            and exc.detail
            and exc.detail not in _STARLETTE_DEFAULT_MESSAGES
        ):
            message = exc.detail
        else:
            message = default_message
        return error_response(
            status_code=exc.status_code,
            code=code,
            message=message,
            details=None,
            headers=dict(exc.headers) if exc.headers else None,
        )

    @app.exception_handler(Exception)
    async def handle_unexpected_error(_request: Request, exc: Exception) -> JSONResponse:
        logger.exception("Erro interno não tratado na requisição.", exc_info=exc)
        return error_response(
            status_code=500,
            code="internal_server_error",
            message="Erro interno do servidor.",
            details=None,
        )
