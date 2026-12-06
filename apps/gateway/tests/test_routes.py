from datetime import UTC, datetime, timedelta
from uuid import uuid4

import jwt
import pytest
from gateway.config import GatewaySettings
from gateway.dependencies import get_auth_service
from gateway.main import create_app
from httpx import ASGITransport, AsyncClient


async def _login(client: AsyncClient, email: str, password: str) -> dict:
    resp = await client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": password},
    )
    assert resp.status_code == 200, resp.text
    return resp.json()


async def test_root_and_health_endpoints(client: AsyncClient, fake_pool):
    import importlib.util
    from pathlib import Path

    entrypoint_path = Path(__file__).resolve().parents[1] / "src" / "main.py"
    spec = importlib.util.spec_from_file_location("gateway_entrypoint_main", entrypoint_path)
    assert spec is not None and spec.loader is not None
    entrypoint = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(entrypoint)
    assert entrypoint.app.title == "DSM Conecta API"

    root_resp = await client.get("/")
    assert root_resp.status_code == 200
    assert root_resp.json() == {"status": "ok"}

    health_ok = await client.get("/health")
    assert health_ok.status_code == 200
    assert health_ok.json() == {
        "status": "ok",
        "database": "up",
        "mqtt": "disabled",
    }

    fake_pool.healthy = False
    health_down = await client.get("/health")
    assert health_down.status_code == 503
    assert health_down.json() == {
        "status": "degraded",
        "database": "down",
        "mqtt": "disabled",
    }


async def test_login_and_me_flow(client: AsyncClient, test_settings: GatewaySettings):
    data = await _login(
        client,
        test_settings.admin_initial_email,
        test_settings.admin_initial_password.get_secret_value(),
    )
    assert data["token_type"] == "bearer"
    assert data["expires_in"] == 3600
    assert data["user"]["email"] == test_settings.admin_initial_email
    assert data["user"]["role"] == "coordenador"
    assert "password_hash" not in data["user"]

    me_resp = await client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {data['access_token']}"},
    )
    assert me_resp.status_code == 200
    assert me_resp.json()["id"] == data["user"]["id"]
    assert "password_hash" not in me_resp.json()


async def test_login_errors_return_standardized_envelope(client: AsyncClient):
    bad_pass = await client.post(
        "/api/v1/auth/login",
        json={"email": "coordenacao@fatec.sp.gov.br", "password": "wrong"},
    )
    assert bad_pass.status_code == 401
    assert bad_pass.json()["error"]["code"] == "invalid_credentials"
    assert bad_pass.json()["error"]["details"] is None

    invalid_email = await client.post(
        "/api/v1/auth/login",
        json={"email": "not-an-email", "password": "123"},
    )
    assert invalid_email.status_code == 422
    assert invalid_email.json()["error"]["code"] == "validation_error"
    assert isinstance(invalid_email.json()["error"]["details"], list)

    missing_email = await client.post(
        "/api/v1/auth/login",
        json={"password": "SuperSecretNotEchoed!99"},
    )
    assert missing_email.status_code == 422
    assert missing_email.json()["error"]["code"] == "validation_error"
    assert "SuperSecretNotEchoed!99" not in missing_email.text


async def test_me_auth_error_codes(
    client: AsyncClient, test_settings: GatewaySettings
):
    missing = await client.get("/api/v1/auth/me")
    assert missing.status_code == 401
    assert missing.json()["error"]["code"] == "token_missing"

    invalid = await client.get(
        "/api/v1/auth/me", headers={"Authorization": "Bearer invalid.token.here"}
    )
    assert invalid.status_code == 401
    assert invalid.json()["error"]["code"] == "token_invalid"

    now = datetime.now(UTC)
    expired_token = jwt.encode(
        {
            "sub": str(uuid4()),
            "email": "coordenacao@fatec.sp.gov.br",
            "role": "coordenador",
            "iat": int((now - timedelta(hours=2)).timestamp()),
            "exp": int((now - timedelta(minutes=1)).timestamp()),
        },
        test_settings.jwt_secret.get_secret_value(),
        algorithm="HS256",
    )
    expired = await client.get(
        "/api/v1/auth/me", headers={"Authorization": f"Bearer {expired_token}"}
    )
    assert expired.status_code == 401
    assert expired.json()["error"]["code"] == "token_expired"


async def test_admin_users_crud_and_rbac(
    client: AsyncClient, test_settings: GatewaySettings
):
    coord_login = await _login(
        client,
        test_settings.admin_initial_email,
        test_settings.admin_initial_password.get_secret_value(),
    )
    coord_headers = {"Authorization": f"Bearer {coord_login['access_token']}"}
    coord_id = coord_login["user"]["id"]

    create_resp = await client.post(
        "/api/v1/admin/users",
        headers=coord_headers,
        json={
            "email": "editor@fatec.sp.gov.br",
            "name": "Editor DSM",
            "password": "EditorPassword@1",
            "role": "editor",
        },
    )
    assert create_resp.status_code == 201
    created = create_resp.json()
    assert created["email"] == "editor@fatec.sp.gov.br"
    assert created["role"] == "editor"
    assert "password_hash" not in created

    duplicate_resp = await client.post(
        "/api/v1/admin/users",
        headers=coord_headers,
        json={
            "email": "editor@fatec.sp.gov.br",
            "name": "Outro Editor",
            "password": "EditorPassword@2",
            "role": "editor",
        },
    )
    assert duplicate_resp.status_code == 409
    assert duplicate_resp.json()["error"]["code"] == "conflict"

    short_pass_resp = await client.post(
        "/api/v1/admin/users",
        headers=coord_headers,
        json={
            "email": "novo@fatec.sp.gov.br",
            "name": "Novo",
            "password": "abc123",
            "role": "editor",
        },
    )
    assert short_pass_resp.status_code == 422
    assert short_pass_resp.json()["error"]["code"] == "validation_error"
    assert "abc123" not in short_pass_resp.text
    assert "input" not in short_pass_resp.json()["error"]["details"][0]

    invalid_query = await client.get(
        "/api/v1/admin/users?limit=0&offset=-1", headers=coord_headers
    )
    assert invalid_query.status_code == 422
    assert invalid_query.json()["error"]["code"] == "validation_error"

    invalid_uuid = await client.patch(
        "/api/v1/admin/users/not-a-uuid",
        headers=coord_headers,
        json={"name": "Teste"},
    )
    assert invalid_uuid.status_code == 422
    assert invalid_uuid.json()["error"]["code"] == "validation_error"

    list_resp = await client.get(
        "/api/v1/admin/users?limit=10&offset=0", headers=coord_headers
    )
    assert list_resp.status_code == 200
    payload = list_resp.json()
    assert payload["total"] == 2
    assert payload["limit"] == 10
    assert payload["offset"] == 0
    assert len(payload["items"]) == 2
    assert all("password_hash" not in item for item in payload["items"])

    editor_login = await _login(client, "editor@fatec.sp.gov.br", "EditorPassword@1")
    editor_headers = {"Authorization": f"Bearer {editor_login['access_token']}"}

    for method, url, body in (
        ("GET", "/api/v1/admin/users", None),
        (
            "POST",
            "/api/v1/admin/users",
            {
                "email": "x@fatec.sp.gov.br",
                "name": "X",
                "password": "Password@123",
                "role": "editor",
            },
        ),
        ("PATCH", f"/api/v1/admin/users/{created['id']}", {"name": "Bloqueado"}),
    ):
        forbidden = await client.request(method, url, headers=editor_headers, json=body)
        assert forbidden.status_code == 403
        assert forbidden.json()["error"]["code"] == "insufficient_permissions"

    self_deactivate = await client.patch(
        f"/api/v1/admin/users/{coord_id}",
        headers=coord_headers,
        json={"is_active": False},
    )
    assert self_deactivate.status_code == 400
    assert self_deactivate.json()["error"]["code"] == "bad_request"

    patch_resp = await client.patch(
        f"/api/v1/admin/users/{created['id']}",
        headers=coord_headers,
        json={"name": "Editor Atualizado", "is_active": False},
    )
    assert patch_resp.status_code == 200
    assert patch_resp.json()["name"] == "Editor Atualizado"
    assert patch_resp.json()["is_active"] is False

    inactive_me = await client.get("/api/v1/auth/me", headers=editor_headers)
    assert inactive_me.status_code == 401
    assert inactive_me.json()["error"]["code"] == "inactive_user"

    not_found = await client.patch(
        f"/api/v1/admin/users/{uuid4()}",
        headers=coord_headers,
        json={"name": "Fantasma"},
    )
    assert not_found.status_code == 404
    assert not_found.json()["error"]["code"] == "resource_not_found"


async def test_require_https_admin_blocks_http_and_allows_forwarded_https(
    users_repo, fake_pool
):
    from gateway.services.auth_service import AuthService

    https_settings = GatewaySettings(
        jwt_secret="https-test-secret-key-with-more-than-32-bytes",
        admin_initial_password="HardenedPassword@2026",
        require_https_admin=True,
    )
    https_auth_service = AuthService(users_repo=users_repo, settings=https_settings)
    await https_auth_service.ensure_initial_admin()

    app = create_app(settings=https_settings, init_db=False)
    app.state.db_pool = fake_pool
    app.dependency_overrides[get_auth_service] = lambda: https_auth_service

    transport = ASGITransport(app=app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        assert (await ac.get("/")).status_code == 200
        assert (await ac.get("/health")).status_code == 200

        blocked_login = await ac.post(
            "/api/v1/auth/login",
            json={
                "email": https_settings.admin_initial_email,
                "password": https_settings.admin_initial_password.get_secret_value(),
            },
        )
        assert blocked_login.status_code == 403
        assert blocked_login.json()["error"]["code"] == "https_required"

        spoofed_login = await ac.post(
            "/api/v1/auth/login",
            headers={"X-Forwarded-Proto": "https, http"},
            json={
                "email": https_settings.admin_initial_email,
                "password": https_settings.admin_initial_password.get_secret_value(),
            },
        )
        assert spoofed_login.status_code == 403
        assert spoofed_login.json()["error"]["code"] == "https_required"

        blocked_admin = await ac.get("/api/v1/admin/users")
        assert blocked_admin.status_code == 403
        assert blocked_admin.json()["error"]["code"] == "https_required"

        allowed_login = await ac.post(
            "/api/v1/auth/login",
            headers={"X-Forwarded-Proto": "https"},
            json={
                "email": https_settings.admin_initial_email,
                "password": https_settings.admin_initial_password.get_secret_value(),
            },
        )
        assert allowed_login.status_code == 200


async def test_unknown_route_method_not_allowed_malformed_json_and_internal_error(
    seeded_app,
):
    @seeded_app.get("/_boom")
    async def boom():
        raise RuntimeError("sensitive internal stacktrace detail")

    transport = ASGITransport(app=seeded_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        not_found = await ac.get("/api/v1/does-not-exist")
        assert not_found.status_code == 404
        assert not_found.json()["error"]["code"] == "resource_not_found"
        assert not_found.json()["error"]["message"] == "Recurso não encontrado."

        wrong_method = await ac.delete("/api/v1/auth/login")
        assert wrong_method.status_code == 405
        assert wrong_method.json()["error"]["code"] == "method_not_allowed"
        assert wrong_method.json()["error"]["message"] == "Método HTTP não permitido."

        bad_json = await ac.post(
            "/api/v1/auth/login",
            content="{invalid-json",
            headers={"Content-Type": "application/json"},
        )
        assert bad_json.status_code == 422
        assert bad_json.json()["error"]["code"] == "validation_error"

        server_err = await ac.get("/_boom")
        assert server_err.status_code == 500
        body = server_err.json()
        assert body["error"]["code"] == "internal_server_error"
        assert body["error"]["details"] is None
        assert "sensitive internal stacktrace detail" not in server_err.text


async def test_openapi_schema_docs_and_cors(client: AsyncClient):
    resp = await client.get("/openapi.json")
    assert resp.status_code == 200
    spec = resp.json()

    assert spec["openapi"].startswith("3.")
    assert spec["info"]["title"] == "DSM Conecta API"
    assert spec["info"]["version"] == "1.0.0"

    tag_names = {tag["name"] for tag in spec["tags"]}
    assert tag_names == {
        "Health",
        "Auth",
        "Admin Users",
        "Public Content",
        "Admin Content",
        "Visitor Interactions",
        "Metrics",
        "Realtime WebSocket",
    }

    security_schemes = spec["components"]["securitySchemes"]
    assert "HTTPBearer" in security_schemes
    assert security_schemes["HTTPBearer"]["type"] == "http"
    assert security_schemes["HTTPBearer"]["scheme"] == "bearer"

    assert {"HTTPBearer": []} in spec["paths"]["/api/v1/auth/me"]["get"]["security"]
    assert {"HTTPBearer": []} in spec["paths"]["/api/v1/admin/users"]["get"]["security"]

    schemas = spec["components"]["schemas"]
    assert "HTTPValidationError" not in schemas
    for schema_name in (
        "LoginRequest",
        "TokenResponse",
        "AdminUserCreate",
        "AdminUserUpdate",
        "AdminUserOut",
        "ErrorResponse",
        "HealthResponse",
    ):
        assert "example" in schemas[schema_name], f"Falta example em {schema_name}"

    assert (await client.get("/docs")).status_code == 200
    assert (await client.get("/redoc")).status_code == 200

    cors_resp = await client.options(
        "/api/v1/auth/login",
        headers={
            "Origin": "http://localhost:8080",
            "Access-Control-Request-Method": "POST",
        },
    )
    assert cors_resp.status_code == 200
    assert cors_resp.headers["access-control-allow-origin"] == "http://localhost:8080"

    for dev_origin in ("http://localhost:54321", "http://127.0.0.1:49152"):
        ephemeral_cors = await client.options(
            "/api/v1/auth/login",
            headers={
                "Origin": dev_origin,
                "Access-Control-Request-Method": "POST",
            },
        )
        assert ephemeral_cors.status_code == 200
        assert ephemeral_cors.headers["access-control-allow-origin"] == dev_origin

    blocked_cors = await client.options(
        "/api/v1/auth/login",
        headers={
            "Origin": "https://evil.example.com",
            "Access-Control-Request-Method": "POST",
        },
    )
    assert "access-control-allow-origin" not in blocked_cors.headers


async def test_cors_blocks_ephemeral_localhost_in_production_mode():
    prod_settings = GatewaySettings(
        environment="production",
        require_https_admin=True,
        jwt_secret="production-secret-key-minimum-32-characters",
        admin_initial_password="ProdStrongPassword@2026",
        cors_allowed_origins="https://dsm.duckdns.org",
    )
    prod_app = create_app(settings=prod_settings, init_db=False)
    async with AsyncClient(
        transport=ASGITransport(app=prod_app, raise_app_exceptions=False),
        base_url="http://testserver",
    ) as ac:
        resp = await ac.options(
            "/api/v1/auth/login",
            headers={
                "Origin": "http://localhost:54321",
                "Access-Control-Request-Method": "POST",
            },
        )
    assert "access-control-allow-origin" not in resp.headers


async def test_lifespan_initializes_pool_seeds_admin_and_runs_hooks(
    monkeypatch: pytest.MonkeyPatch,
    test_settings: GatewaySettings,
    fake_pool,
):
    from gateway import main as gateway_main

    events: list[str] = []

    async def fake_create_pool(dsn: str, *, min_size: int = 2, max_size: int = 10):
        events.append(f"create_pool:{min_size}:{max_size}")
        return fake_pool

    async def fake_close_pool(pool):
        events.append("close_pool")
        await pool.close()

    async def fake_seed(self):
        events.append("seed")
        return True

    monkeypatch.setattr(gateway_main, "create_pool", fake_create_pool)
    monkeypatch.setattr(gateway_main, "close_pool", fake_close_pool)
    monkeypatch.setattr(gateway_main.AuthService, "ensure_initial_admin", fake_seed)

    app = create_app(settings=test_settings, init_db=True)

    async def on_startup(application):
        events.append("hook_start")

    async def on_shutdown(application):
        events.append("hook_stop")

    async def failing_shutdown(application):
        events.append("hook_fail")
        raise RuntimeError("falha no shutdown")

    app.state.startup_hooks.append(on_startup)
    app.state.shutdown_hooks.append(on_shutdown)
    app.state.shutdown_hooks.append(failing_shutdown)

    async with app.router.lifespan_context(app):
        assert app.state.db_pool is fake_pool

    assert events == [
        "create_pool:2:10",
        "seed",
        "hook_start",
        "hook_fail",
        "hook_stop",
        "close_pool",
    ]
    assert fake_pool.closed is True
