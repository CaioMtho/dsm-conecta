from __future__ import annotations

import logging
from collections.abc import AsyncIterator, Awaitable, Callable
from contextlib import asynccontextmanager
from typing import Any

import anyio
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from gateway.analytics import configure_analytics
from gateway.config import (
    DEV_DEFAULT_ADMIN_PASSWORD,
    DEV_DEFAULT_JWT_SECRET,
    GatewaySettings,
)
from gateway.db import (
    DEFAULT_POOL_MAX_SIZE,
    DEFAULT_POOL_MIN_SIZE,
    close_pool,
    create_pool,
)
from gateway.errors import register_exception_handlers
from gateway.repositories.users_repo import UsersRepository
from gateway.routers import admin_content as admin_content_router
from gateway.routers import auth as auth_router
from gateway.routers import health as health_router
from gateway.routers import metrics as metrics_router
from gateway.routers import public_content as public_content_router
from gateway.routers import visitor_interactions as visitor_interactions_router
from gateway.security import get_dummy_password_hash
from gateway.services.auth_service import AuthService
from gateway.ws import router as ws_router

logger = logging.getLogger("gateway.main")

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


def _warn_if_using_dev_secrets(settings: GatewaySettings) -> None:
    if settings.jwt_secret.get_secret_value() == DEV_DEFAULT_JWT_SECRET:
        logger.warning(
            "Gateway iniciado com JWT_SECRET padrão de desenvolvimento; "
            "configure um segredo forte em produção."
        )
    if settings.admin_initial_password.get_secret_value() == DEV_DEFAULT_ADMIN_PASSWORD:
        logger.warning(
            "Gateway iniciado com ADMIN_INITIAL_PASSWORD padrão de desenvolvimento; "
            "altere a senha inicial em produção."
        )


def create_app(
    settings: GatewaySettings | None = None,
    *,
    init_db: bool = True,
) -> FastAPI:
    resolved_settings = settings or GatewaySettings()

    @asynccontextmanager
    async def lifespan(application: FastAPI) -> AsyncIterator[None]:
        _warn_if_using_dev_secrets(resolved_settings)
        await anyio.to_thread.run_sync(get_dummy_password_hash)

        if init_db:
            pool = await create_pool(
                resolved_settings.database_url.get_secret_value(),
                min_size=DEFAULT_POOL_MIN_SIZE,
                max_size=DEFAULT_POOL_MAX_SIZE,
            )
            application.state.db_pool = pool

        try:
            if init_db:
                auth_service = AuthService(
                    users_repo=UsersRepository(application.state.db_pool),
                    settings=resolved_settings,
                )
                await auth_service.ensure_initial_admin()

            for hook in application.state.startup_hooks:
                await hook(application)
            yield
        finally:
            for hook in reversed(application.state.shutdown_hooks):
                try:
                    await hook(application)
                except Exception:
                    logger.exception("Erro ao executar shutdown_hook do Gateway.")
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
    configure_analytics(application, resolved_settings)

    application.add_middleware(
        CORSMiddleware,
        allow_origins=resolved_settings.cors_origins,
        allow_origin_regex=resolved_settings.cors_origin_regex,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    register_exception_handlers(application)
    application.include_router(health_router.router)
    application.include_router(auth_router.router)
    application.include_router(public_content_router.router)
    application.include_router(admin_content_router.router)
    application.include_router(visitor_interactions_router.router)
    application.include_router(metrics_router.admin_router)
    application.include_router(metrics_router.public_router)
    application.include_router(ws_router)
    return application


_default_app: FastAPI | None = None


def __getattr__(name: str) -> Any:
    # Instancia o app padrão apenas sob demanda para evitar leitura de env no import de create_app.
    global _default_app
    if name == "app":
        if _default_app is None:
            _default_app = create_app()
        return _default_app
    raise AttributeError(f"module {__name__!r} has no attribute {name!r}")
