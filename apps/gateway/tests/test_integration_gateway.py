import os
from uuid import uuid4

import asyncpg
import httpx
import pytest
from gateway.config import GatewaySettings
from gateway.main import create_app
from httpx import ASGITransport, AsyncClient


def _integration_dsn() -> str:
    return os.getenv(
        "TEST_DATABASE_URL",
        os.getenv(
            "DATABASE_URL",
            "postgresql://dsm_user:dsm_password@127.0.0.1:5432/dsm_conecta",
        ),
    )


async def _ensure_db_reachable(dsn: str) -> None:
    try:
        conn = await asyncpg.connect(dsn, timeout=2.0)
        await conn.close()
    except (OSError, asyncpg.PostgresError, TimeoutError) as exc:
        if os.getenv("CI_REQUIRE_INTEGRATION") == "1":
            pytest.fail(f"TimescaleDB indisponível em CI_REQUIRE_INTEGRATION=1: {exc}")
        pytest.skip(f"TimescaleDB indisponível localmente: {exc}")


@pytest.mark.integration
async def test_gateway_lifespan_seed_idempotency_and_auth_against_timescaledb():
    dsn = _integration_dsn()
    await _ensure_db_reachable(dsn)

    settings = GatewaySettings(
        database_url=dsn,
        jwt_secret="integration-test-jwt-secret-key-min-32-bytes",
        require_https_admin=False,
    )

    app_first = create_app(settings=settings, init_db=True)
    async with app_first.router.lifespan_context(app_first):
        pass

    app_second = create_app(settings=settings, init_db=True)
    created_email = f"it-editor-{uuid4().hex[:8]}@fatec.sp.gov.br"
    async with app_second.router.lifespan_context(app_second):
        try:
            transport = ASGITransport(app=app_second, raise_app_exceptions=False)
            async with AsyncClient(
                transport=transport, base_url="http://testserver"
            ) as ac:
                health = await ac.get("/health")
                assert health.status_code == 200
                assert health.json()["database"] == "up"

                login = await ac.post(
                    "/api/v1/auth/login",
                    json={
                        "email": settings.admin_initial_email,
                        "password": settings.admin_initial_password.get_secret_value(),
                    },
                )
                assert login.status_code == 200
                token = login.json()["access_token"]
                headers = {"Authorization": f"Bearer {token}"}

                created = await ac.post(
                    "/api/v1/admin/users",
                    headers=headers,
                    json={
                        "email": created_email,
                        "name": "Editor Integração",
                        "password": "Password@2026",
                        "role": "editor",
                    },
                )
                assert created.status_code == 201
                created_id = created.json()["id"]

                duplicate = await ac.post(
                    "/api/v1/admin/users",
                    headers=headers,
                    json={
                        "email": created_email,
                        "name": "Editor Duplicado",
                        "password": "Password@2026",
                        "role": "editor",
                    },
                )
                assert duplicate.status_code == 409
                assert duplicate.json()["error"]["code"] == "conflict"

                listed = await ac.get("/api/v1/admin/users", headers=headers)
                assert listed.status_code == 200
                emails = [u["email"] for u in listed.json()["items"]]
                assert emails.count(settings.admin_initial_email) == 1
                assert created_email in emails

                patched = await ac.patch(
                    f"/api/v1/admin/users/{created_id}",
                    headers=headers,
                    json={"name": "Editor Atualizado", "is_active": False},
                )
                assert patched.status_code == 200
                assert patched.json()["is_active"] is False
        finally:
            await app_second.state.db_pool.execute(
                "DELETE FROM admin_users WHERE email = $1",
                created_email,
            )


@pytest.mark.integration
async def test_gateway_http_smoke_through_nginx():
    base_url = os.getenv("GATEWAY_BASE_URL", "http://127.0.0.1:80")
    try:
        async with AsyncClient(
            base_url=base_url, timeout=5.0, trust_env=False
        ) as ac:
            health = await ac.get("/health")
            openapi = await ac.get("/openapi.json")
    except (OSError, httpx.HTTPError) as exc:
        if os.getenv("CI_REQUIRE_INTEGRATION") == "1":
            pytest.fail(
                f"Gateway/Nginx indisponível em CI_REQUIRE_INTEGRATION=1: {exc}"
            )
        pytest.skip(f"Gateway/Nginx indisponível localmente: {exc}")

    assert health.status_code == 200
    assert health.json()["database"] == "up"
    assert openapi.status_code == 200
    assert openapi.json()["info"]["title"] == "DSM Conecta API"
