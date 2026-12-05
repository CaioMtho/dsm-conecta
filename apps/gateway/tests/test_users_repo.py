from datetime import UTC, datetime
from uuid import uuid4

import asyncpg
import pytest
from gateway.db import check_health, close_pool, create_pool
from gateway.errors import AppError
from gateway.repositories.users_repo import UsersRepository


class StubPool:
    def __init__(self) -> None:
        self.fetchrow_results: list = []
        self.fetch_results: list = []
        self.fetchval_results: list = []
        self.calls: list[tuple[str, str, tuple]] = []
        self.raise_on_fetchrow: Exception | None = None
        self.closed = False

    async def fetchrow(self, query: str, *args):
        self.calls.append(("fetchrow", query, args))
        if self.raise_on_fetchrow is not None:
            raise self.raise_on_fetchrow
        return self.fetchrow_results.pop(0) if self.fetchrow_results else None

    async def fetch(self, query: str, *args):
        self.calls.append(("fetch", query, args))
        return self.fetch_results.pop(0) if self.fetch_results else []

    async def fetchval(self, query: str, *args, timeout: float | None = None):
        self.calls.append(("fetchval", query, args))
        return self.fetchval_results.pop(0) if self.fetchval_results else None

    async def close(self) -> None:
        self.closed = True


def _sample_row(**overrides):
    now = datetime.now(UTC)
    row = {
        "id": uuid4(),
        "email": "coordenacao@fatec.sp.gov.br",
        "name": "Coordenação DSM",
        "password_hash": "$argon2id$v=19$m=65536,t=3,p=4$salt$hash",
        "role": "coordenador",
        "is_active": True,
        "created_at": now,
        "updated_at": now,
    }
    row.update(overrides)
    return row


async def test_db_helpers_create_check_and_close(monkeypatch: pytest.MonkeyPatch):
    stub = StubPool()
    captured: dict = {}

    async def fake_asyncpg_create_pool(dsn: str, *, min_size: int, max_size: int):
        captured["dsn"] = dsn
        captured["min_size"] = min_size
        captured["max_size"] = max_size
        return stub

    monkeypatch.setattr(asyncpg, "create_pool", fake_asyncpg_create_pool)

    pool = await create_pool("postgresql://u:p@localhost:5432/db")
    assert pool is stub
    assert captured == {
        "dsn": "postgresql://u:p@localhost:5432/db",
        "min_size": 2,
        "max_size": 10,
    }

    stub.fetchval_results.append(1)
    assert await check_health(pool) is True
    assert await check_health(None) is False

    await close_pool(pool)
    assert stub.closed is True


async def test_users_repository_queries_and_conflict():
    pool = StubPool()
    repo = UsersRepository(pool)  # type: ignore[arg-type]

    row = _sample_row()
    pool.fetchrow_results.append(row)
    found = await repo.get_by_email("  COORDENACAO@FATEC.SP.GOV.BR ")
    assert found is not None
    assert found.id == row["id"]
    assert pool.calls[-1][2] == ("coordenacao@fatec.sp.gov.br",)

    pool.fetchrow_results.append(row)
    by_id = await repo.get_by_id(row["id"])
    assert by_id is not None
    assert by_id.email == row["email"]

    pool.fetchval_results.append(1)
    pool.fetch_results.append([row])
    items, total = await repo.list_users(limit=10, offset=0)
    assert total == 1
    assert len(items) == 1

    pool.fetchrow_results.append(row)
    created = await repo.create_user(
        email="Novo@Fatec.sp.gov.br",
        name="Novo",
        password_hash="hash",
        role="editor",
    )
    assert created.id == row["id"]
    assert pool.calls[-1][2][0] == "novo@fatec.sp.gov.br"

    pool.raise_on_fetchrow = asyncpg.UniqueViolationError("duplicate key")
    with pytest.raises(AppError) as exc_info:
        await repo.create_user(
            email="novo@fatec.sp.gov.br",
            name="Novo",
            password_hash="hash",
            role="editor",
        )
    assert exc_info.value.status_code == 409
    assert exc_info.value.code == "conflict"
    pool.raise_on_fetchrow = None

    pool.fetchrow_results.append(row)
    updated = await repo.update_user(
        row["id"],
        name="Atualizado",
        role="editor",
        is_active=False,
        password_hash="new-hash",
    )
    assert updated is not None

    pool.fetchrow_results.append(row)
    unchanged = await repo.update_user(row["id"])
    assert unchanged is not None

    pool.fetchrow_results.append(row)
    seeded = await repo.seed_initial_admin(
        email="coordenacao@fatec.sp.gov.br",
        name="Coordenação DSM",
        password_hash="hash",
    )
    assert seeded is not None
