from __future__ import annotations

from collections.abc import Awaitable, Callable
from typing import Annotated
from uuid import UUID

import asyncpg
from fastapi import Depends, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from gateway.config import GatewaySettings
from gateway.errors import AppError
from gateway.repositories.users_repo import UsersRepository
from gateway.schemas.auth import AdminUserOut, UserRole
from gateway.security import decode_access_token
from gateway.services.auth_service import AuthService

_BEARER_HEADERS = {"WWW-Authenticate": "Bearer"}

bearer_scheme = HTTPBearer(
    auto_error=False,
    scheme_name="HTTPBearer",
    description="Token JWT Bearer obtido via POST /api/v1/auth/login.",
)


def get_settings(request: Request) -> GatewaySettings:
    return request.app.state.settings


def get_db_pool(request: Request) -> asyncpg.Pool:
    pool = getattr(request.app.state, "db_pool", None)
    if pool is None:
        raise AppError(
            status_code=503,
            code="service_unavailable",
            message="Pool de banco de dados indisponível.",
        )
    return pool


SettingsDep = Annotated[GatewaySettings, Depends(get_settings)]
DbPoolDep = Annotated[asyncpg.Pool, Depends(get_db_pool)]
BearerCredentialsDep = Annotated[
    HTTPAuthorizationCredentials | None, Depends(bearer_scheme)
]


def get_auth_service(
    pool: DbPoolDep,
    settings: SettingsDep,
) -> AuthService:
    return AuthService(users_repo=UsersRepository(pool), settings=settings)


AuthServiceDep = Annotated[AuthService, Depends(get_auth_service)]


def enforce_https_admin(
    request: Request,
    settings: SettingsDep,
) -> None:
    if not settings.require_https_admin:
        return

    forwarded_headers = request.headers.getlist("x-forwarded-proto")
    last_proto = ""
    if forwarded_headers:
        raw_last = forwarded_headers[-1]
        parts = [p.strip().lower() for p in raw_last.split(",") if p.strip()]
        if parts:
            last_proto = parts[-1]

    scheme = (request.url.scheme or str(request.scope.get("scheme", ""))).lower()
    if last_proto == "https" or (not last_proto and scheme == "https"):
        return

    raise AppError(
        status_code=403,
        code="https_required",
        message="Rotas administrativas exigem conexão segura via HTTPS.",
    )


async def get_current_user(
    request: Request,
    credentials: BearerCredentialsDep,
    auth_service: AuthServiceDep,
    settings: SettingsDep,
) -> AdminUserOut:
    if credentials is None:
        raw_auth = request.headers.get("authorization")
        if raw_auth and raw_auth.strip():
            raise AppError(
                status_code=401,
                code="token_invalid",
                message="Esquema de autenticação inválido. Utilize Bearer <token>.",
                headers=_BEARER_HEADERS,
            )
        raise AppError(
            status_code=401,
            code="token_missing",
            message="Token de autenticação não fornecido.",
            headers=_BEARER_HEADERS,
        )

    if credentials.scheme.lower() != "bearer" or not credentials.credentials.strip():
        raise AppError(
            status_code=401,
            code="token_invalid",
            message="Token de autenticação inválido.",
            headers=_BEARER_HEADERS,
        )

    payload = decode_access_token(
        credentials.credentials,
        secret=settings.jwt_secret.get_secret_value(),
        algorithm=settings.jwt_algorithm,
    )
    user_id = UUID(str(payload["sub"]))
    user = await auth_service.get_user_record(user_id)
    if user is None:
        raise AppError(
            status_code=401,
            code="token_invalid",
            message="Token de autenticação inválido.",
            headers=_BEARER_HEADERS,
        )
    if not user.is_active:
        raise AppError(
            status_code=401,
            code="inactive_user",
            message="Usuário administrativo inativo.",
            headers=_BEARER_HEADERS,
        )
    return AdminUserOut.model_validate(user)


CurrentUserDep = Annotated[AdminUserOut, Depends(get_current_user)]


def require_roles(
    *allowed_roles: UserRole,
) -> Callable[..., Awaitable[AdminUserOut]]:
    allowed = frozenset(allowed_roles)

    async def _role_guard(current_user: CurrentUserDep) -> AdminUserOut:
        if current_user.role not in allowed:
            raise AppError(
                status_code=403,
                code="insufficient_permissions",
                message="Permissões insuficientes para acessar este recurso.",
            )
        return current_user

    return _role_guard
