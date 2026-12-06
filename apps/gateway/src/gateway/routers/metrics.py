from __future__ import annotations

from datetime import datetime
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, Query, Request, Response
from fastapi.responses import StreamingResponse
from schemas import EventCategory, EventSource

from gateway.analytics.engine import DEFAULT_TOP_LIMIT, MAX_TOP_LIMIT
from gateway.analytics.models import RealtimeSnapshot
from gateway.dependencies import (
    DbPoolDep,
    SettingsDep,
    enforce_https_admin,
    require_roles,
)
from gateway.repositories.metrics_repo import MetricsRepository
from gateway.schemas.auth import AdminUserOut
from gateway.schemas.common import ErrorResponse
from gateway.schemas.metrics import (
    ExportMetricsJsonResponse,
    HistoricalMetricsResponse,
    PublicMetricsResponse,
)
from gateway.services.metrics_service import MetricsService

EditorOrCoordinatorDep = Annotated[
    AdminUserOut, Depends(require_roles("editor", "coordenador"))
]


def get_metrics_service(pool: DbPoolDep, settings: SettingsDep) -> MetricsService:
    return MetricsService(
        repo=MetricsRepository(pool, max_rows=settings.metrics_max_rows)
    )


MetricsServiceDep = Annotated[MetricsService, Depends(get_metrics_service)]

admin_router = APIRouter(
    prefix="/api/v1/admin/metrics",
    tags=["Metrics"],
    dependencies=[Depends(enforce_https_admin)],
)

public_router = APIRouter(
    prefix="/api/v1/metrics",
    tags=["Metrics"],
)


@admin_router.get(
    "/realtime",
    response_model=RealtimeSnapshot,
    responses={
        401: {"model": ErrorResponse, "description": "Não autenticado."},
        403: {
            "model": ErrorResponse,
            "description": "Permissões insuficientes ou HTTPS obrigatório.",
        },
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Consultar snapshot analítico em tempo real (RF19–RF22)",
)
async def get_realtime_metrics(
    request: Request,
    _user: EditorOrCoordinatorDep,
    window: Annotated[Literal["1m", "5m", "15m", "60m"], Query()] = "5m",
    top_limit: Annotated[int, Query(ge=1, le=MAX_TOP_LIMIT)] = DEFAULT_TOP_LIMIT,
) -> RealtimeSnapshot:
    engine = request.app.state.analytics_engine
    return engine.get_snapshot(window, top_limit=top_limit)


@admin_router.get(
    "/historical",
    response_model=HistoricalMetricsResponse,
    responses={
        401: {"model": ErrorResponse, "description": "Não autenticado."},
        403: {
            "model": ErrorResponse,
            "description": "Permissões insuficientes ou HTTPS obrigatório.",
        },
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Consultar métricas históricas em continuous aggregates (RF19–RF21)",
)
async def get_historical_metrics(
    _user: EditorOrCoordinatorDep,
    service: MetricsServiceDep,
    granularity: Annotated[Literal["hour", "day"], Query()] = "hour",
    from_dt: Annotated[datetime | None, Query(alias="from")] = None,
    to_dt: Annotated[datetime | None, Query(alias="to")] = None,
    category: Annotated[EventCategory | None, Query()] = None,
    source: Annotated[EventSource | None, Query()] = None,
) -> HistoricalMetricsResponse:
    return await service.get_historical(
        granularity=granularity,
        from_dt=from_dt,
        to_dt=to_dt,
        category=category.value if category is not None else None,
        source=source.value if source is not None else None,
    )


@public_router.get(
    "/public",
    response_model=PublicMetricsResponse,
    responses={
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Consultar métricas públicas anonimizadas com corte mínimo RN08 (RF25)",
)
async def get_public_metrics(
    service: MetricsServiceDep,
    granularity: Annotated[Literal["hour", "day"], Query()] = "day",
    from_dt: Annotated[datetime | None, Query(alias="from")] = None,
    to_dt: Annotated[datetime | None, Query(alias="to")] = None,
) -> PublicMetricsResponse:
    return await service.get_public(
        granularity=granularity,
        from_dt=from_dt,
        to_dt=to_dt,
    )


async def _build_export_response(
    *,
    service: MetricsService,
    export_format: Literal["csv", "json"],
    granularity: Literal["hour", "day"],
    from_dt: datetime | None,
    to_dt: datetime | None,
    public_only: bool,
    filename_prefix: str,
) -> Response:
    if export_format == "csv":
        csv_stream = await service.stream_export_csv(
            granularity=granularity,
            from_dt=from_dt,
            to_dt=to_dt,
            public_only=public_only,
        )
        return StreamingResponse(
            csv_stream,
            media_type="text/csv; charset=utf-8",
            headers={
                "Content-Disposition": (
                    f'attachment; filename="{filename_prefix}-{granularity}.csv"'
                )
            },
        )

    json_payload = await service.export_json(
        granularity=granularity,
        from_dt=from_dt,
        to_dt=to_dt,
        public_only=public_only,
    )
    return Response(
        content=json_payload.model_dump_json(by_alias=True),
        media_type="application/json; charset=utf-8",
        headers={
            "Content-Disposition": (
                f'attachment; filename="{filename_prefix}-{granularity}.json"'
            )
        },
    )


@public_router.get(
    "/public/export",
    response_model=ExportMetricsJsonResponse,
    responses={
        200: {
            "description": "Arquivo CSV ou JSON de dados abertos anonimizados.",
            "content": {
                "text/csv": {"schema": {"type": "string"}},
                "application/json": {},
            },
        },
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Exportar dados abertos anonimizados em CSV ou JSON (RNF03, RN08, RNF16)",
    description=(
        "Exporta métricas agregadas públicas em formato CSV ou JSON para dados abertos "
        "(RNF03, RNF16), aplicando obrigatoriamente a supressão de grupos com menos de "
        "10 ocorrências (RN08) e sem expor identificadores individuais."
    ),
)
async def export_public_metrics(
    service: MetricsServiceDep,
    export_format: Annotated[Literal["csv", "json"], Query(alias="format")],
    granularity: Annotated[Literal["hour", "day"], Query()] = "day",
    from_dt: Annotated[datetime | None, Query(alias="from")] = None,
    to_dt: Annotated[datetime | None, Query(alias="to")] = None,
) -> Response:
    return await _build_export_response(
        service=service,
        export_format=export_format,
        granularity=granularity,
        from_dt=from_dt,
        to_dt=to_dt,
        public_only=True,
        filename_prefix="dsm-conecta-dados-abertos",
    )


@admin_router.get(
    "/export",
    response_model=ExportMetricsJsonResponse,
    responses={
        200: {
            "description": "Arquivo CSV ou JSON exportado.",
            "content": {
                "text/csv": {"schema": {"type": "string"}},
                "application/json": {},
            },
        },
        401: {"model": ErrorResponse, "description": "Não autenticado."},
        403: {
            "model": ErrorResponse,
            "description": "Permissões insuficientes ou HTTPS obrigatório.",
        },
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Exportar métricas agregadas em CSV ou JSON (RF24)",
)
async def export_metrics(
    _user: EditorOrCoordinatorDep,
    service: MetricsServiceDep,
    export_format: Annotated[Literal["csv", "json"], Query(alias="format")],
    granularity: Annotated[Literal["hour", "day"], Query()] = "day",
    from_dt: Annotated[datetime | None, Query(alias="from")] = None,
    to_dt: Annotated[datetime | None, Query(alias="to")] = None,
    public_only: Annotated[bool, Query()] = False,
) -> Response:
    return await _build_export_response(
        service=service,
        export_format=export_format,
        granularity=granularity,
        from_dt=from_dt,
        to_dt=to_dt,
        public_only=public_only,
        filename_prefix="dsm-conecta-metrics",
    )
