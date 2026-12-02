from __future__ import annotations

from datetime import UTC, datetime
from uuid import UUID, uuid4

import pytest
from gateway.config import GatewaySettings
from gateway.dependencies import get_auth_service
from gateway.errors import AppError
from gateway.main import create_app
from gateway.repositories.users_repo import AdminUserRecord
from gateway.services.auth_service import AuthService
from httpx import ASGITransport, AsyncClient


class FakePool:
    def __init__(self, *, healthy: bool = True) -> None:
        self.healthy = healthy
        self.closed = False

    async def fetchval(self, query: str, *args, timeout: float | None = None):
        if not self.healthy:
            raise ConnectionError("Banco indisponível")
        return 1

    async def close(self) -> None:
        self.closed = True


class InMemoryUsersRepository:
    def __init__(self) -> None:
        self._users: dict[UUID, AdminUserRecord] = {}

    async def get_by_email(self, email: str) -> AdminUserRecord | None:
        normalized = email.strip().lower()
        for user in self._users.values():
            if user.email == normalized:
                return user
        return None

    async def get_by_id(self, user_id: UUID) -> AdminUserRecord | None:
        return self._users.get(user_id)

    async def list_users(
        self, *, limit: int = 20, offset: int = 0
    ) -> tuple[list[AdminUserRecord], int]:
        ordered = sorted(self._users.values(), key=lambda u: (u.created_at, str(u.id)))
        return ordered[offset : offset + limit], len(ordered)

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
        if await self.get_by_email(normalized) is not None:
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe um usuário cadastrado com este e-mail.",
            )
        now = datetime.now(UTC)
        record = AdminUserRecord(
            id=uuid4(),
            email=normalized,
            name=name.strip(),
            password_hash=password_hash,
            role=role,
            is_active=is_active,
            created_at=now,
            updated_at=now,
        )
        self._users[record.id] = record
        return record

    async def update_user(
        self,
        user_id: UUID,
        *,
        name: str | None = None,
        role: str | None = None,
        is_active: bool | None = None,
        password_hash: str | None = None,
    ) -> AdminUserRecord | None:
        existing = self._users.get(user_id)
        if existing is None:
            return None
        updated = AdminUserRecord(
            id=existing.id,
            email=existing.email,
            name=name.strip() if name is not None else existing.name,
            password_hash=(
                password_hash if password_hash is not None else existing.password_hash
            ),
            role=role if role is not None else existing.role,
            is_active=is_active if is_active is not None else existing.is_active,
            created_at=existing.created_at,
            updated_at=datetime.now(UTC),
        )
        self._users[user_id] = updated
        return updated

    async def seed_initial_admin(
        self,
        *,
        email: str,
        name: str,
        password_hash: str,
    ) -> AdminUserRecord | None:
        normalized = email.strip().lower()
        if await self.get_by_email(normalized) is not None:
            return None
        return await self.create_user(
            email=normalized,
            name=name,
            password_hash=password_hash,
            role="coordenador",
            is_active=True,
        )


@pytest.fixture
def test_settings() -> GatewaySettings:
    return GatewaySettings(
        database_url="postgresql://dsm_user:dsm_password@localhost:5432/dsm_conecta",
        jwt_secret="test-secret-key-with-at-least-32-characters-long",
        jwt_algorithm="HS256",
        jwt_access_token_expire_minutes=60,
        admin_initial_email="coordenacao@fatec.sp.gov.br",
        admin_initial_password="Admin@DSM2026",
        admin_initial_name="Coordenação DSM",
        cors_allowed_origins="http://localhost:8080,http://localhost:3000",
        require_https_admin=False,
    )


@pytest.fixture
def users_repo() -> InMemoryUsersRepository:
    return InMemoryUsersRepository()


@pytest.fixture
def auth_service(
    users_repo: InMemoryUsersRepository, test_settings: GatewaySettings
) -> AuthService:
    return AuthService(users_repo=users_repo, settings=test_settings)


@pytest.fixture
def fake_pool() -> FakePool:
    return FakePool(healthy=True)


@pytest.fixture
async def seeded_app(
    test_settings: GatewaySettings,
    auth_service: AuthService,
    fake_pool: FakePool,
):
    await auth_service.ensure_initial_admin()
    app = create_app(settings=test_settings, init_db=False)
    app.state.db_pool = fake_pool
    app.state.mqtt_status = "disabled"
    app.dependency_overrides[get_auth_service] = lambda: auth_service
    return app


@pytest.fixture
async def client(seeded_app):
    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        yield ac
