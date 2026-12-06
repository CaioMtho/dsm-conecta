from __future__ import annotations

import inspect
from contextlib import suppress
from uuid import UUID

from fastapi import APIRouter, Query, WebSocket, WebSocketDisconnect, status

from gateway.analytics.engine import ALLOWED_WINDOWS, DEFAULT_TOP_LIMIT, MAX_TOP_LIMIT
from gateway.config import GatewaySettings
from gateway.dependencies import get_auth_service
from gateway.errors import AppError
from gateway.repositories.users_repo import UsersRepository
from gateway.security import decode_access_token
from gateway.services.auth_service import AuthService
from gateway.ws.manager import MetricsWebSocketManager

router = APIRouter(tags=["Realtime WebSocket"])

_ALLOWED_ADMIN_ROLES = frozenset({"editor", "coordenador"})
MAX_WS_CLOSE_REASON_BYTES = 123


def _truncate_close_reason(
    reason: str,
    max_bytes: int = MAX_WS_CLOSE_REASON_BYTES,
) -> str:
    encoded = reason.encode("utf-8")
    if len(encoded) <= max_bytes:
        return reason
    return encoded[:max_bytes].decode("utf-8", errors="ignore")


async def _close_policy_violation(websocket: WebSocket, reason: str) -> None:
    # Aceitar antes de fechar garante que o cliente receba o frame Close 1008 em ASGI/uvicorn.
    safe_reason = _truncate_close_reason(reason)
    with suppress(WebSocketDisconnect, RuntimeError):
        await websocket.accept()
        await websocket.close(
            code=status.WS_1008_POLICY_VIOLATION,
            reason=safe_reason,
        )


def _is_https_or_wss(websocket: WebSocket) -> bool:
    forwarded_headers = websocket.headers.getlist("x-forwarded-proto")
    last_proto = ""
    if forwarded_headers:
        parts = [p.strip().lower() for p in forwarded_headers[-1].split(",") if p.strip()]
        if parts:
            last_proto = parts[-1]
    scheme = (websocket.url.scheme or str(websocket.scope.get("scheme", ""))).lower()
    return last_proto == "https" or (not last_proto and scheme in ("wss", "https"))


def _extract_ws_token(websocket: WebSocket, query_token: str | None) -> str | None:
    if query_token is not None and query_token.strip():
        return query_token.strip()
    auth_header = websocket.headers.get("authorization")
    if not auth_header:
        return None
    scheme_part, _, creds = auth_header.strip().partition(" ")
    if scheme_part.lower() != "bearer" or not creds.strip():
        return None
    return creds.strip()


async def _resolve_auth_service(
    websocket: WebSocket,
    settings: GatewaySettings,
) -> AuthService | None:
    override = websocket.app.dependency_overrides.get(get_auth_service)
    if override is not None:
        resolved = override()
        if inspect.isawaitable(resolved):
            return await resolved
        return resolved
    pool = getattr(websocket.app.state, "db_pool", None)
    if pool is None:
        return None
    return AuthService(users_repo=UsersRepository(pool), settings=settings)


async def _authenticate_ws_admin(
    websocket: WebSocket,
    query_token: str | None,
) -> bool:
    settings: GatewaySettings = websocket.app.state.settings
    if settings.require_https_admin and not _is_https_or_wss(websocket):
        await _close_policy_violation(websocket, "Conexão segura WSS/HTTPS obrigatória.")
        return False

    raw_token = _extract_ws_token(websocket, query_token)
    if not raw_token:
        await _close_policy_violation(websocket, "Token de autenticação não fornecido.")
        return False

    try:
        payload = decode_access_token(
            raw_token,
            secret=settings.jwt_secret.get_secret_value(),
            algorithm=settings.jwt_algorithm,
        )
        user_id = UUID(str(payload["sub"]))
    except (AppError, ValueError, TypeError):
        await _close_policy_violation(websocket, "Token de autenticação inválido ou expirado.")
        return False

    auth_service = await _resolve_auth_service(websocket, settings)
    if auth_service is None:
        await _close_policy_violation(websocket, "Serviço de autenticação indisponível.")
        return False

    user = await auth_service.get_user_record(user_id)
    if user is None or not user.is_active or user.role not in _ALLOWED_ADMIN_ROLES:
        await _close_policy_violation(websocket, "Usuário sem permissão para acesso.")
        return False

    return True


def _validate_ws_params(window: str, top_limit: int) -> str | None:
    if window not in ALLOWED_WINDOWS:
        return "Parâmetro window inválido."
    if not (1 <= top_limit <= MAX_TOP_LIMIT):
        return "Parâmetro top_limit inválido."
    return None


async def _serve_ws_stream(
    websocket: WebSocket,
    *,
    window: str,
    top_limit: int,
    is_public: bool,
) -> None:
    validation_error = _validate_ws_params(window, top_limit)
    if validation_error is not None:
        await _close_policy_violation(websocket, validation_error)
        return

    await websocket.accept()
    ws_manager: MetricsWebSocketManager = websocket.app.state.ws_manager
    client = await ws_manager.connect(
        websocket,
        window=window,
        is_public=is_public,
        top_limit=top_limit,
    )
    try:
        while True:
            message = await websocket.receive()
            if message.get("type") == "websocket.disconnect":
                break
    except WebSocketDisconnect:
        pass
    finally:
        await ws_manager.disconnect(client)


@router.websocket("/api/v1/ws/metrics")
async def websocket_admin_metrics(
    websocket: WebSocket,
    window: str = Query(default="5m"),
    token: str | None = Query(default=None),
    top_limit: int = Query(default=DEFAULT_TOP_LIMIT),
) -> None:
    if not await _authenticate_ws_admin(websocket, token):
        return
    await _serve_ws_stream(
        websocket,
        window=window,
        top_limit=top_limit,
        is_public=False,
    )


@router.websocket("/api/v1/ws/public-metrics")
async def websocket_public_metrics(
    websocket: WebSocket,
    window: str = Query(default="5m"),
    top_limit: int = Query(default=DEFAULT_TOP_LIMIT),
) -> None:
    await _serve_ws_stream(
        websocket,
        window=window,
        top_limit=top_limit,
        is_public=True,
    )
