from __future__ import annotations

from uuid import UUID

from gateway.config import GatewaySettings
from gateway.errors import AppError
from gateway.repositories.users_repo import AdminUserRecord, UsersRepositoryProtocol
from gateway.schemas.auth import (
    AdminUserCreate,
    AdminUserOut,
    AdminUserUpdate,
    TokenResponse,
)
from gateway.schemas.common import PaginatedResponse
from gateway.security import (
    create_access_token,
    get_dummy_password_hash,
    hash_password_async,
    verify_password_async,
)

_INVALID_CREDENTIALS_HEADERS = {"WWW-Authenticate": "Bearer"}


class AuthService:
    def __init__(
        self,
        *,
        users_repo: UsersRepositoryProtocol,
        settings: GatewaySettings,
    ) -> None:
        self._users_repo = users_repo
        self._settings = settings

    async def ensure_initial_admin(self) -> bool:
        email = str(self._settings.admin_initial_email).strip().lower()
        existing = await self._users_repo.get_by_email(email)
        if existing is not None:
            return False

        password_hash = await hash_password_async(
            self._settings.admin_initial_password.get_secret_value()
        )
        created = await self._users_repo.seed_initial_admin(
            email=email,
            name=self._settings.admin_initial_name,
            password_hash=password_hash,
        )
        return created is not None

    async def authenticate(self, email: str, password: str) -> TokenResponse:
        user = await self._users_repo.get_by_email(email)

        if user is None:
            await verify_password_async(password, get_dummy_password_hash())
            raise AppError(
                status_code=401,
                code="invalid_credentials",
                message="Credenciais inválidas.",
                headers=_INVALID_CREDENTIALS_HEADERS,
            )

        password_valid = await verify_password_async(password, user.password_hash)
        if not user.is_active or not password_valid:
            raise AppError(
                status_code=401,
                code="invalid_credentials",
                message="Credenciais inválidas.",
                headers=_INVALID_CREDENTIALS_HEADERS,
            )

        token, expires_in = create_access_token(
            user_id=user.id,
            email=user.email,
            role=user.role,
            secret=self._settings.jwt_secret.get_secret_value(),
            expires_minutes=self._settings.jwt_access_token_expire_minutes,
            algorithm=self._settings.jwt_algorithm,
        )
        return TokenResponse(
            access_token=token,
            token_type="bearer",
            expires_in=expires_in,
            user=AdminUserOut.model_validate(user),
        )

    async def get_user_record(self, user_id: UUID) -> AdminUserRecord | None:
        return await self._users_repo.get_by_id(user_id)

    async def list_users(
        self, *, limit: int = 20, offset: int = 0
    ) -> PaginatedResponse[AdminUserOut]:
        records, total = await self._users_repo.list_users(limit=limit, offset=offset)
        return PaginatedResponse[AdminUserOut](
            items=[AdminUserOut.model_validate(record) for record in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def create_user(self, payload: AdminUserCreate) -> AdminUserOut:
        normalized_email = str(payload.email).strip().lower()
        existing = await self._users_repo.get_by_email(normalized_email)
        if existing is not None:
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe um usuário cadastrado com este e-mail.",
            )

        password_hash = await hash_password_async(payload.password)
        created = await self._users_repo.create_user(
            email=normalized_email,
            name=payload.name,
            password_hash=password_hash,
            role=payload.role,
            is_active=True,
        )
        return AdminUserOut.model_validate(created)

    async def update_user(
        self,
        user_id: UUID,
        payload: AdminUserUpdate,
        *,
        acting_user_id: UUID,
    ) -> AdminUserOut:
        if user_id == acting_user_id and payload.is_active is False:
            raise AppError(
                status_code=400,
                code="bad_request",
                message="O coordenador não pode desativar a própria conta.",
            )
        if (
            user_id == acting_user_id
            and payload.role is not None
            and payload.role != "coordenador"
        ):
            raise AppError(
                status_code=400,
                code="bad_request",
                message="O coordenador não pode remover o próprio papel de coordenador.",
            )

        password_hash = (
            await hash_password_async(payload.password)
            if payload.password is not None
            else None
        )
        updated = await self._users_repo.update_user(
            user_id,
            name=payload.name,
            role=payload.role,
            is_active=payload.is_active,
            password_hash=password_hash,
        )
        if updated is None:
            raise AppError(
                status_code=404,
                code="resource_not_found",
                message="Usuário administrativo não encontrado.",
            )
        return AdminUserOut.model_validate(updated)
