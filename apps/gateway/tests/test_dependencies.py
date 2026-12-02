from datetime import UTC, datetime, timedelta
from types import SimpleNamespace
from uuid import uuid4

import jwt
import pytest
from fastapi.security import HTTPAuthorizationCredentials
from gateway.config import GatewaySettings
from gateway.dependencies import (
    enforce_https_admin,
    get_current_user,
    get_db_pool,
    require_roles,
)
from gateway.errors import AppError
from gateway.schemas.auth import AdminUserCreate, AdminUserOut
from gateway.security import create_access_token
from gateway.services.auth_service import AuthService
from starlette.requests import Request


def _make_request(
    *,
    scheme: str = "http",
    headers: dict[str, str] | list[tuple[str, str]] | None = None,
    state_attrs: dict | None = None,
) -> Request:
    items = headers.items() if isinstance(headers, dict) else (headers or [])
    raw_headers = [
        (k.lower().encode("latin-1"), v.encode("latin-1")) for k, v in items
    ]
    app_state = SimpleNamespace(**(state_attrs or {}))
    scope = {
        "type": "http",
        "method": "GET",
        "path": "/api/v1/auth/me",
        "scheme": scheme,
        "server": ("testserver", 443 if scheme == "https" else 80),
        "headers": raw_headers,
        "app": SimpleNamespace(state=app_state),
    }
    return Request(scope)


def _hardened_https_settings() -> GatewaySettings:
    return GatewaySettings(
        require_https_admin=True,
        jwt_secret="hardened-jwt-secret-key-with-at-least-32-chars",
        admin_initial_password="HardenedPassword@2026",
    )


def test_enforce_https_admin_allows_http_when_disabled(test_settings: GatewaySettings):
    req = _make_request(scheme="http")
    enforce_https_admin(req, settings=test_settings)


def test_enforce_https_admin_blocks_http_and_spoofed_forwarded_proto():
    settings = _hardened_https_settings()

    for req in (
        _make_request(scheme="http"),
        _make_request(scheme="http", headers={"X-Forwarded-Proto": "https, http"}),
        _make_request(
            scheme="http",
            headers=[
                ("X-Forwarded-Proto", "https"),
                ("X-Forwarded-Proto", "http"),
            ],
        ),
    ):
        with pytest.raises(AppError) as exc_info:
            enforce_https_admin(req, settings=settings)
        assert exc_info.value.status_code == 403
        assert exc_info.value.code == "https_required"


def test_enforce_https_admin_allows_forwarded_https_or_https_scheme():
    settings = _hardened_https_settings()

    enforce_https_admin(
        _make_request(scheme="http", headers={"X-Forwarded-Proto": "https"}),
        settings=settings,
    )
    enforce_https_admin(
        _make_request(scheme="http", headers={"X-Forwarded-Proto": "http, https"}),
        settings=settings,
    )
    enforce_https_admin(_make_request(scheme="https"), settings=settings)


def test_get_db_pool_returns_pool_or_raises_when_missing():
    sentinel_pool = object()
    req = _make_request(state_attrs={"db_pool": sentinel_pool})
    assert get_db_pool(req) is sentinel_pool

    missing_req = _make_request(state_attrs={"db_pool": None})
    with pytest.raises(AppError) as exc_info:
        get_db_pool(missing_req)
    assert exc_info.value.status_code == 503


async def test_get_current_user_handles_missing_invalid_expired_and_inactive(
    auth_service: AuthService,
    users_repo,
    test_settings: GatewaySettings,
):
    await auth_service.ensure_initial_admin()
    coord = (await auth_service.list_users(limit=10, offset=0)).items[0]
    secret = test_settings.jwt_secret.get_secret_value()

    with pytest.raises(AppError) as missing:
        await get_current_user(
            request=_make_request(),
            credentials=None,
            auth_service=auth_service,
            settings=test_settings,
        )
    assert missing.value.status_code == 401
    assert missing.value.code == "token_missing"

    with pytest.raises(AppError) as non_bearer:
        await get_current_user(
            request=_make_request(headers={"Authorization": "Basic abc123"}),
            credentials=None,
            auth_service=auth_service,
            settings=test_settings,
        )
    assert non_bearer.value.status_code == 401
    assert non_bearer.value.code == "token_invalid"

    now = datetime.now(UTC)
    expired_jwt = jwt.encode(
        {
            "sub": str(coord.id),
            "email": coord.email,
            "role": coord.role,
            "iat": int((now - timedelta(hours=2)).timestamp()),
            "exp": int((now - timedelta(minutes=1)).timestamp()),
        },
        secret,
        algorithm="HS256",
    )
    with pytest.raises(AppError) as expired:
        await get_current_user(
            request=_make_request(headers={"Authorization": f"Bearer {expired_jwt}"}),
            credentials=HTTPAuthorizationCredentials(
                scheme="Bearer", credentials=expired_jwt
            ),
            auth_service=auth_service,
            settings=test_settings,
        )
    assert expired.value.status_code == 401
    assert expired.value.code == "token_expired"

    editor = await auth_service.create_user(
        AdminUserCreate(
            email="editor@fatec.sp.gov.br",
            name="Editor",
            password="Password@123",
            role="editor",
        )
    )
    editor_token, _ = create_access_token(
        user_id=editor.id,
        email=editor.email,
        role=editor.role,
        secret=secret,
        expires_minutes=60,
    )
    await users_repo.update_user(editor.id, is_active=False)

    with pytest.raises(AppError) as inactive:
        await get_current_user(
            request=_make_request(headers={"Authorization": f"Bearer {editor_token}"}),
            credentials=HTTPAuthorizationCredentials(
                scheme="Bearer", credentials=editor_token
            ),
            auth_service=auth_service,
            settings=test_settings,
        )
    assert inactive.value.status_code == 401
    assert inactive.value.code == "inactive_user"

    orphan_token, _ = create_access_token(
        user_id=uuid4(),
        email="ghost@fatec.sp.gov.br",
        role="editor",
        secret=secret,
        expires_minutes=60,
    )
    with pytest.raises(AppError) as orphan:
        await get_current_user(
            request=_make_request(headers={"Authorization": f"Bearer {orphan_token}"}),
            credentials=HTTPAuthorizationCredentials(
                scheme="Bearer", credentials=orphan_token
            ),
            auth_service=auth_service,
            settings=test_settings,
        )
    assert orphan.value.status_code == 401
    assert orphan.value.code == "token_invalid"

    valid_token, _ = create_access_token(
        user_id=coord.id,
        email=coord.email,
        role=coord.role,
        secret=secret,
        expires_minutes=60,
    )
    resolved = await get_current_user(
        request=_make_request(headers={"Authorization": f"Bearer {valid_token}"}),
        credentials=HTTPAuthorizationCredentials(
            scheme="Bearer", credentials=valid_token
        ),
        auth_service=auth_service,
        settings=test_settings,
    )
    assert resolved.id == coord.id


async def test_require_roles_allows_authorized_and_blocks_unauthorized():
    guard = require_roles("coordenador")
    now = datetime.now(UTC)

    coord = AdminUserOut(
        id=uuid4(),
        email="coord@fatec.sp.gov.br",
        name="Coord",
        role="coordenador",
        is_active=True,
        created_at=now,
        updated_at=now,
    )
    editor = AdminUserOut(
        id=uuid4(),
        email="editor@fatec.sp.gov.br",
        name="Editor",
        role="editor",
        is_active=True,
        created_at=now,
        updated_at=now,
    )

    assert await guard(current_user=coord) == coord

    with pytest.raises(AppError) as exc_info:
        await guard(current_user=editor)
    assert exc_info.value.status_code == 403
    assert exc_info.value.code == "insufficient_permissions"
