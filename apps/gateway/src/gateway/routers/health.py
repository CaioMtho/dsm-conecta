from __future__ import annotations

from fastapi import APIRouter, Request, Response

from gateway.db import check_health
from gateway.schemas.common import HealthResponse, RootStatusResponse

router = APIRouter(tags=["Health"])


@router.get(
    "/",
    response_model=RootStatusResponse,
    summary="Verificação básica de disponibilidade",
)
async def read_root() -> RootStatusResponse:
    return RootStatusResponse(status="ok")


@router.get(
    "/health",
    response_model=HealthResponse,
    responses={
        200: {"model": HealthResponse, "description": "Gateway e banco saudáveis."},
        503: {"model": HealthResponse, "description": "Banco de dados indisponível."},
    },
    summary="Verificação detalhada de saúde do Gateway",
)
async def health_check(request: Request, response: Response) -> HealthResponse:
    pool = getattr(request.app.state, "db_pool", None)
    mqtt_status = getattr(request.app.state, "mqtt_status", "disabled")
    db_up = await check_health(pool)

    if not db_up:
        response.status_code = 503
        return HealthResponse(status="degraded", database="down", mqtt=mqtt_status)

    return HealthResponse(status="ok", database="up", mqtt=mqtt_status)
