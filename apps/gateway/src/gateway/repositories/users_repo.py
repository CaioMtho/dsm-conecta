from __future__ import annotations

from collections.abc import Mapping
from dataclasses import dataclass
from datetime import datetime
from typing import Any, Protocol
from uuid import UUID

import asyncpg

from gateway.errors import AppError

_USER_COLUMNS = (
    "id, email, name, password_hash, role, is_active, created_at, updated_at"
)


@dataclass(frozen=True)
class AdminUserRecord:
    id: UUID
    email: str
    name: str
    password_hash: str
    role: str
    is_active: bool
    created_at: datetime
    updated_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> AdminUserRecord:
        return cls(
            id=row["id"],
            email=row["email"],
            name=row["name"],
            password_hash=row["password_hash"],
            role=row["role"],
            is_active=row["is_active"],
            created_at=row["created_at"],
            updated_at=row["updated_at"],
        )


class UsersRepositoryProtocol(Protocol):
    async def get_by_email(self, email: str) -> AdminUserRecord | None: ...
    async def get_by_id(self, user_id: UUID) -> AdminUserRecord | None: ...
    async def list_users(
        self, *, limit: int = 20, offset: int = 0
    ) -> tuple[list[AdminUserRecord], int]: ...
    async def create_user(
        self,
        *,
        email: str,
        name: str,
        password_hash: str,
        role: str,
        is_active: bool = True,
    ) -> AdminUserRecord: ...
    async def update_user(
        self,
        user_id: UUID,
        *,
        name: str | None = None,
        role: str | None = None,
        is_active: bool | None = None,
        password_hash: str | None = None,
    ) -> AdminUserRecord | None: ...
    async def seed_initial_admin(
        self,
        *,
        email: str,
        name: str,
        password_hash: str,
    ) -> AdminUserRecord | None: ...


class UsersRepository:
    def __init__(self, pool: asyncpg.Pool) -> None:
        self._pool = pool

    async def get_by_email(self, email: str) -> AdminUserRecord | None:
        normalized = email.strip().lower()
        row = await self._pool.fetchrow(
            f"SELECT {_USER_COLUMNS} FROM admin_users WHERE lower(email) = $1",
            normalized,
        )
        return AdminUserRecord.from_row(row) if row is not None else None

    async def get_by_id(self, user_id: UUID) -> AdminUserRecord | None:
        row = await self._pool.fetchrow(
            f"SELECT {_USER_COLUMNS} FROM admin_users WHERE id = $1",
            user_id,
        )
        return AdminUserRecord.from_row(row) if row is not None else None

    async def list_users(
        self, *, limit: int = 20, offset: int = 0
    ) -> tuple[list[AdminUserRecord], int]:
        total = int(await self._pool.fetchval("SELECT COUNT(*) FROM admin_users") or 0)
        rows = await self._pool.fetch(
            f"SELECT {_USER_COLUMNS} FROM admin_users "
            "ORDER BY created_at ASC, id ASC LIMIT $1 OFFSET $2",
            limit,
            offset,
        )
        return [AdminUserRecord.from_row(row) for row in rows], total

    async def create_user(
        self,
        *,
        email: str,
        name: str,
        password_hash: str,
        role: str,
        is_active: bool = True,
    ) -> AdminUserRecord:
        normalized = email.strip().lower()
        try:
            row = await self._pool.fetchrow(
                "INSERT INTO admin_users (email, name, password_hash, role, is_active) "
                f"VALUES ($1, $2, $3, $4, $5) RETURNING {_USER_COLUMNS}",
                normalized,
                name.strip(),
                password_hash,
                role,
                is_active,
            )
        except asyncpg.UniqueViolationError as exc:
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe um usuário cadastrado com este e-mail.",
            ) from exc
        assert row is not None
        return AdminUserRecord.from_row(row)

    async def update_user(
        self,
        user_id: UUID,
        *,
        name: str | None = None,
        role: str | None = None,
        is_active: bool | None = None,
        password_hash: str | None = None,
    ) -> AdminUserRecord | None:
        assignments: list[str] = []
        values: list[Any] = []

        if name is not None:
            values.append(name.strip())
            assignments.append(f"name = ${len(values)}")
        if role is not None:
            values.append(role)
            assignments.append(f"role = ${len(values)}")
        if is_active is not None:
            values.append(is_active)
            assignments.append(f"is_active = ${len(values)}")
        if password_hash is not None:
            values.append(password_hash)
            assignments.append(f"password_hash = ${len(values)}")

        if not assignments:
            return await self.get_by_id(user_id)

        assignments.append("updated_at = now()")
        values.append(user_id)
        query = (
            f"UPDATE admin_users SET {', '.join(assignments)} "
            f"WHERE id = ${len(values)} RETURNING {_USER_COLUMNS}"
        )
        row = await self._pool.fetchrow(query, *values)
        return AdminUserRecord.from_row(row) if row is not None else None

    async def seed_initial_admin(
        self,
        *,
        email: str,
        name: str,
        password_hash: str,
    ) -> AdminUserRecord | None:
        normalized = email.strip().lower()
        row = await self._pool.fetchrow(
            "INSERT INTO admin_users (email, name, password_hash, role, is_active) "
            "VALUES ($1, $2, $3, 'coordenador', TRUE) "
            f"ON CONFLICT (email) DO NOTHING RETURNING {_USER_COLUMNS}",
            normalized,
            name.strip(),
            password_hash,
        )
        return AdminUserRecord.from_row(row) if row is not None else None
