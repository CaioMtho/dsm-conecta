from __future__ import annotations

from datetime import UTC, datetime, timedelta
from functools import lru_cache
from typing import Any
from uuid import UUID

import anyio
import jwt
from pwdlib import PasswordHash
from pwdlib.exceptions import PwdlibError
from pwdlib.hashers.argon2 import Argon2Hasher

from gateway.errors import AppError

# Parâmetros OWASP para Argon2id (19 MiB) compatíveis com o limite de memória do container.
_password_hasher = PasswordHash(
    (Argon2Hasher(memory_cost=19456, time_cost=2, parallelism=1),)
)
_argon2_limiter = anyio.CapacityLimiter(2)
_VALID_ROLES = {"coordenador", "editor"}
_BEARER_HEADERS = {"WWW-Authenticate": "Bearer"}


def hash_password(password: str) -> str:
    return _password_hasher.hash(password)


def verify_password(plain_password: str, password_hash: str) -> bool:
    if not password_hash:
        return False
    try:
        return _password_hasher.verify(plain_password, password_hash)
    except (PwdlibError, ValueError):
        return False


async def hash_password_async(password: str) -> str:
    return await anyio.to_thread.run_sync(
        hash_password,
        password,
        limiter=_argon2_limiter,
    )


async def verify_password_async(plain_password: str, password_hash: str) -> bool:
    return await anyio.to_thread.run_sync(
        verify_password,
        plain_password,
        password_hash,
        limiter=_argon2_limiter,
    )


@lru_cache(maxsize=1)
def get_dummy_password_hash() -> str:
    # Mantém o custo Argon2id constante mesmo quando o usuário não existe.
    return hash_password("dsm-conecta-dummy-constant-time-secret")


def create_access_token(
    *,
    user_id: UUID | str,
    email: str,
    role: str,
    secret: str,
    expires_minutes: int,
    algorithm: str = "HS256",
) -> tuple[str, int]:
    now = datetime.now(UTC)
    expires_delta = timedelta(minutes=expires_minutes)
    expires_in = int(expires_delta.total_seconds())
    payload = {
        "sub": str(user_id),
        "email": email,
        "role": role,
        "iat": int(now.timestamp()),
        "exp": int((now + expires_delta).timestamp()),
    }
    token = jwt.encode(payload, secret, algorithm=algorithm)
    return token, expires_in


def decode_access_token(
    token: str,
    *,
    secret: str,
    algorithm: str = "HS256",
) -> dict[str, Any]:
    try:
        payload = jwt.decode(
            token,
            secret,
            algorithms=[algorithm],
            options={"require": ["sub", "email", "role", "iat", "exp"]},
        )
    except jwt.ExpiredSignatureError as exc:
        raise AppError(
            status_code=401,
            code="token_expired",
            message="Token de autenticação expirado.",
            headers=_BEARER_HEADERS,
        ) from exc
    except jwt.InvalidTokenError as exc:
        raise AppError(
            status_code=401,
            code="token_invalid",
            message="Token de autenticação inválido.",
            headers=_BEARER_HEADERS,
        ) from exc

    try:
        UUID(str(payload["sub"]))
    except (ValueError, TypeError) as exc:
        raise AppError(
            status_code=401,
            code="token_invalid",
            message="Token de autenticação inválido.",
            headers=_BEARER_HEADERS,
        ) from exc

    if payload.get("role") not in _VALID_ROLES:
        raise AppError(
            status_code=401,
            code="token_invalid",
            message="Token de autenticação inválido.",
            headers=_BEARER_HEADERS,
        )

    return payload
