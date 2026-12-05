from __future__ import annotations

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Query, status

from gateway.dependencies import (
    AuthServiceDep,
    CurrentUserDep,
    enforce_https_admin,
    require_roles,
)
from gateway.schemas.auth import (
    AdminUserCreate,
    AdminUserOut,
    AdminUserUpdate,
    LoginRequest,
    TokenResponse,
)
from gateway.schemas.common import ErrorResponse, PaginatedResponse

CoordinatorDep = Annotated[AdminUserOut, Depends(require_roles("coordenador"))]

router = APIRouter(
    prefix="/api/v1",
    dependencies=[Depends(enforce_https_admin)],
)


@router.post(
    "/auth/login",
    tags=["Auth"],
    response_model=TokenResponse,
    responses={
        401: {"model": ErrorResponse, "description": "Credenciais inválidas."},
        403: {"model": ErrorResponse, "description": "HTTPS obrigatório."},
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Autenticar usuário administrativo e emitir JWT",
)
async def login(
    payload: LoginRequest,
    auth_service: AuthServiceDep,
) -> TokenResponse:
    return await auth_service.authenticate(
        email=str(payload.email),
        password=payload.password,
    )


@router.get(
    "/auth/me",
    tags=["Auth"],
    response_model=AdminUserOut,
    responses={
        401: {
            "model": ErrorResponse,
            "description": "Token ausente, inválido ou expirado.",
        },
        403: {"model": ErrorResponse, "description": "HTTPS obrigatório."},
    },
    summary="Retornar perfil do usuário administrativo autenticado",
)
async def read_current_user(current_user: CurrentUserDep) -> AdminUserOut:
    return current_user


@router.get(
    "/admin/users",
    tags=["Admin Users"],
    response_model=PaginatedResponse[AdminUserOut],
    responses={
        401: {"model": ErrorResponse, "description": "Não autenticado."},
        403: {
            "model": ErrorResponse,
            "description": "Permissões insuficientes ou HTTPS obrigatório.",
        },
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Listar usuários administrativos (somente coordenador)",
)
async def list_admin_users(
    _coordinator: CoordinatorDep,
    auth_service: AuthServiceDep,
    limit: Annotated[int, Query(ge=1, le=100)] = 20,
    offset: Annotated[int, Query(ge=0)] = 0,
) -> PaginatedResponse[AdminUserOut]:
    return await auth_service.list_users(limit=limit, offset=offset)


@router.post(
    "/admin/users",
    tags=["Admin Users"],
    response_model=AdminUserOut,
    status_code=status.HTTP_201_CREATED,
    responses={
        401: {"model": ErrorResponse, "description": "Não autenticado."},
        403: {
            "model": ErrorResponse,
            "description": "Permissões insuficientes ou HTTPS obrigatório.",
        },
        409: {"model": ErrorResponse, "description": "E-mail já cadastrado."},
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Criar usuário administrativo (somente coordenador)",
)
async def create_admin_user(
    payload: AdminUserCreate,
    _coordinator: CoordinatorDep,
    auth_service: AuthServiceDep,
) -> AdminUserOut:
    return await auth_service.create_user(payload)


@router.patch(
    "/admin/users/{user_id}",
    tags=["Admin Users"],
    response_model=AdminUserOut,
    responses={
        400: {
            "model": ErrorResponse,
            "description": "Auto-desativação não permitida.",
        },
        401: {"model": ErrorResponse, "description": "Não autenticado."},
        403: {
            "model": ErrorResponse,
            "description": "Permissões insuficientes ou HTTPS obrigatório.",
        },
        404: {"model": ErrorResponse, "description": "Usuário não encontrado."},
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Atualizar usuário administrativo (somente coordenador)",
)
async def update_admin_user(
    user_id: UUID,
    payload: AdminUserUpdate,
    coordinator: CoordinatorDep,
    auth_service: AuthServiceDep,
) -> AdminUserOut:
    return await auth_service.update_user(
        user_id,
        payload,
        acting_user_id=coordinator.id,
    )
