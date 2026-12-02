from __future__ import annotations

from collections.abc import AsyncIterator, Awaitable, Callable
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from gateway.config import GatewaySettings
from gateway.db import (
    DEFAULT_POOL_MAX_SIZE,
    DEFAULT_POOL_MIN_SIZE,
    close_pool,
    create_pool,
)
from gateway.errors import register_exception_handlers
from gateway.repositories.users_repo import UsersRepository
from gateway.routers import auth as auth_router
from gateway.routers import health as health_router
from gateway.services.auth_service import AuthService

LifecycleHook = Callable[[FastAPI], Awaitable[None]]

OPENAPI_TAGS = [
    {"name": "Health", "description": "Verificação de disponibilidade e saúde do serviço."},
    {"name": "Auth", "description": "Autenticação JWT administrativa e perfil autenticado."},
    {"name": "Admin Users", "description": "Gestão de usuários administrativos (RBAC coordenador)."},
    {"name": "Public Content", "description": "Consulta pública de conteúdo do curso DSM."},
    {"name": "Admin Content", "description": "CRUD administrativo de conteúdo e workflow de aprovação."},
    {"name": "Visitor Interactions", "description": "Interações do visitante: dúvidas, quiz vocacional e check-in."},
    {"name": "Metrics", "description": "Métricas agregadas públicas e administrativas."},
    {"name": "Realtime WebSocket", "description": "Streaming em tempo real de eventos e métricas."},
]


def create_app(
    settings: GatewaySettings | None = None,
    *,
    init_db: bool = True,
) -> FastAPI:
    resolved_settings = settings or GatewaySettings()

    @asynccontextmanager
    async def lifespan(application: FastAPI) -> AsyncIterator[None]:
        if init_db:
            pool = await create_pool(
                resolved_settings.database_url.get_secret_value(),
                min_size=DEFAULT_POOL_MIN_SIZE,
                max_size=DEFAULT_POOL_MAX_SIZE,
            )
            application.state.db_pool = pool
            try:
                auth_service = AuthService(
                    users_repo=UsersRepository(pool),
                    settings=resolved_settings,
                )
                await auth_service.ensure_initial_admin()
            except Exception:
                await close_pool(pool)
                application.state.db_pool = None
                raise

        try:
            for hook in application.state.startup_hooks:
                await hook(application)
            yield
        finally:
            for hook in reversed(application.state.shutdown_hooks):
                await hook(application)
            if init_db:
                await close_pool(getattr(application.state, "db_pool", None))
                application.state.db_pool = None

    application = FastAPI(
        title="DSM Conecta API",
        version="1.0.0",
        description=(
            "API Gateway do projeto DSM Conecta com autenticação JWT, "
            "controle de acesso por papel (RBAC) e documentação OpenAPI 3."
        ),
        docs_url="/docs",
        redoc_url="/redoc",
        openapi_url="/openapi.json",
        openapi_tags=OPENAPI_TAGS,
        lifespan=lifespan,
    )

    application.state.settings = resolved_settings
    application.state.db_pool = None
    application.state.mqtt_status = "disabled"
    application.state.startup_hooks: list[LifecycleHook] = []
    application.state.shutdown_hooks: list[LifecycleHook] = []

    application.add_middleware(
        CORSMiddleware,
        allow_origins=resolved_settings.cors_origins,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    register_exception_handlers(application)
    application.include_router(health_router.router)
    application.include_router(auth_router.router)
    return application


app = create_app()
