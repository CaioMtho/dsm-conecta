from uuid import uuid4

import pytest
from gateway.errors import AppError
from gateway.schemas.auth import AdminUserCreate, AdminUserUpdate
from gateway.security import decode_access_token
from gateway.services import auth_service as auth_service_module
from gateway.services.auth_service import AuthService


async def test_ensure_initial_admin_is_idempotent(auth_service: AuthService, users_repo):
    created_first = await auth_service.ensure_initial_admin()
    created_second = await auth_service.ensure_initial_admin()

    assert created_first is True
    assert created_second is False

    users, total = await users_repo.list_users(limit=10, offset=0)
    assert total == 1
    assert users[0].email == "coordenacao@fatec.sp.gov.br"
    assert users[0].role == "coordenador"
    assert users[0].password_hash.startswith("$argon2id$")


async def test_authenticate_returns_jwt_and_user_info(
    auth_service: AuthService, test_settings
):
    await auth_service.ensure_initial_admin()

    response = await auth_service.authenticate(
        email="COORDENACAO@FATEC.SP.GOV.BR",
        password=test_settings.admin_initial_password.get_secret_value(),
    )

    assert response.token_type == "bearer"
    assert response.expires_in == 3600
    assert response.user.email == "coordenacao@fatec.sp.gov.br"
    assert response.user.role == "coordenador"
    assert response.user.is_active is True

    claims = decode_access_token(
        response.access_token,
        secret=test_settings.jwt_secret.get_secret_value(),
    )
    assert claims["sub"] == str(response.user.id)
    assert claims["email"] == "coordenacao@fatec.sp.gov.br"
    assert claims["role"] == "coordenador"


async def test_authenticate_performs_constant_time_check_for_nonexistent_and_inactive_users(
    auth_service: AuthService,
    users_repo,
    monkeypatch: pytest.MonkeyPatch,
):
    await auth_service.ensure_initial_admin()
    inactive = await auth_service.create_user(
        AdminUserCreate(
            email="inativo@fatec.sp.gov.br",
            name="Editor Inativo",
            password="Password@123",
            role="editor",
        )
    )
    await users_repo.update_user(inactive.id, is_active=False)

    verify_calls: list[tuple[str, str]] = []
    real_verify = auth_service_module.verify_password_async

    async def spy_verify(plain: str, hashed: str) -> bool:
        verify_calls.append((plain, hashed))
        return await real_verify(plain, hashed)

    monkeypatch.setattr(auth_service_module, "verify_password_async", spy_verify)

    with pytest.raises(AppError) as missing_exc:
        await auth_service.authenticate("naoexiste@fatec.sp.gov.br", "Password@123")
    assert missing_exc.value.status_code == 401
    assert missing_exc.value.code == "invalid_credentials"

    with pytest.raises(AppError) as inactive_exc:
        await auth_service.authenticate("inativo@fatec.sp.gov.br", "Password@123")
    assert inactive_exc.value.status_code == 401
    assert inactive_exc.value.code == "invalid_credentials"

    assert len(verify_calls) == 2


async def test_create_list_and_update_users(auth_service: AuthService):
    await auth_service.ensure_initial_admin()
    coord = (await auth_service.list_users(limit=10, offset=0)).items[0]

    editor = await auth_service.create_user(
        AdminUserCreate(
            email="editor@fatec.sp.gov.br",
            name="Editor DSM",
            password="EditorPassword@1",
            role="editor",
        )
    )
    assert editor.email == "editor@fatec.sp.gov.br"
    assert editor.role == "editor"
    assert not hasattr(editor, "password_hash")

    with pytest.raises(AppError) as dup:
        await auth_service.create_user(
            AdminUserCreate(
                email="EDITOR@FATEC.SP.GOV.BR",
                name="Outro Editor",
                password="EditorPassword@2",
                role="editor",
            )
        )
    assert dup.value.status_code == 409
    assert dup.value.code == "conflict"

    page = await auth_service.list_users(limit=1, offset=1)
    assert page.total == 2
    assert page.limit == 1
    assert page.offset == 1
    assert len(page.items) == 1

    updated = await auth_service.update_user(
        editor.id,
        AdminUserUpdate(
            name="Editor Promovido",
            role="coordenador",
            password="NewPassword@2026",
            is_active=True,
        ),
        acting_user_id=coord.id,
    )
    assert updated.name == "Editor Promovido"
    assert updated.role == "coordenador"

    login = await auth_service.authenticate("editor@fatec.sp.gov.br", "NewPassword@2026")
    assert login.user.id == editor.id


async def test_coordinator_cannot_deactivate_or_demote_self(auth_service: AuthService):
    await auth_service.ensure_initial_admin()
    coord = (await auth_service.list_users(limit=10, offset=0)).items[0]

    with pytest.raises(AppError) as exc_info:
        await auth_service.update_user(
            coord.id,
            AdminUserUpdate(is_active=False),
            acting_user_id=coord.id,
        )

    assert exc_info.value.status_code == 400
    assert exc_info.value.code == "bad_request"

    with pytest.raises(AppError) as demote_exc:
        await auth_service.update_user(
            coord.id,
            AdminUserUpdate(role="editor"),
            acting_user_id=coord.id,
        )

    assert demote_exc.value.status_code == 400
    assert demote_exc.value.code == "bad_request"


def test_user_schemas_reject_whitespace_only_name_and_password():
    from pydantic import ValidationError

    with pytest.raises(ValidationError):
        AdminUserCreate(
            email="u@fatec.sp.gov.br",
            name="   ",
            password="Password@123",
            role="editor",
        )

    with pytest.raises(ValidationError):
        AdminUserCreate(
            email="u@fatec.sp.gov.br",
            name=" A ",
            password="Password@123",
            role="editor",
        )

    with pytest.raises(ValidationError):
        AdminUserCreate(
            email="u@fatec.sp.gov.br",
            name="Usuario",
            password="        ",
            role="editor",
        )

    with pytest.raises(ValidationError):
        AdminUserUpdate(name="   ")

    with pytest.raises(ValidationError):
        AdminUserUpdate(password="        ")


async def test_update_nonexistent_user_raises_404(auth_service: AuthService):
    with pytest.raises(AppError) as exc_info:
        await auth_service.update_user(
            uuid4(),
            AdminUserUpdate(name="Novo Nome"),
            acting_user_id=uuid4(),
        )
    assert exc_info.value.status_code == 404
    assert exc_info.value.code == "resource_not_found"
