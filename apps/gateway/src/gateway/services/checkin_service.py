from __future__ import annotations

import hmac
import math
from collections.abc import Callable
from datetime import UTC, datetime
from uuid import UUID

from gateway.errors import AppError
from gateway.repositories.visitor_interactions_repo import (
    EventCheckinsRepositoryProtocol,
)
from gateway.schemas.visitor_interactions import (
    EventCheckinRequest,
    EventCheckinResponse,
    QrCodeCheckinRequest,
)

EARTH_RADIUS_METERS = 6371000.0
MAX_CHECKIN_DISTANCE_METERS = 150.0

UtcClock = Callable[[], datetime]


def default_utc_clock() -> datetime:
    return datetime.now(UTC)


def _to_utc(dt: datetime) -> datetime:
    if dt.tzinfo is None or dt.utcoffset() is None:
        raise ValueError("Datetime must be timezone-aware.")
    return dt.astimezone(UTC)


def haversine_distance_meters(
    lat1: float,
    lon1: float,
    lat2: float,
    lon2: float,
) -> float:
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    delta_phi = math.radians(lat2 - lat1)
    delta_lambda = math.radians(lon2 - lon1)

    a = (
        math.sin(delta_phi / 2.0) ** 2
        + math.cos(phi1) * math.cos(phi2) * math.sin(delta_lambda / 2.0) ** 2
    )
    c = 2.0 * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))
    return EARTH_RADIUS_METERS * c


class EventCheckinService:
    def __init__(
        self,
        *,
        repo: EventCheckinsRepositoryProtocol,
        clock: UtcClock = default_utc_clock,
    ) -> None:
        self._repo = repo
        self._clock = clock

    async def register_checkin(
        self,
        *,
        event_id: UUID,
        payload: EventCheckinRequest,
    ) -> EventCheckinResponse:
        event = await self._repo.get_event_for_checkin(event_id)
        if event is None or event.status != "publicado":
            raise AppError(
                status_code=404,
                code="resource_not_found",
                message="Evento não encontrado.",
            )

        now_utc = _to_utc(self._clock())
        starts_at = _to_utc(event.starts_at)
        ends_at = _to_utc(event.ends_at)
        if not (starts_at <= now_utc <= ends_at):
            raise AppError(
                status_code=422,
                code="event_outside_time_window",
                message="O check-in só é permitido durante o horário oficial do evento.",
            )

        latitude: float | None = None
        longitude: float | None = None
        distance_meters: float | None = None

        if isinstance(payload, QrCodeCheckinRequest):
            if not hmac.compare_digest(
                payload.qr_token.encode("utf-8"),
                event.qr_token.encode("utf-8"),
            ):
                raise AppError(
                    status_code=400,
                    code="invalid_qr_token",
                    message="Código QR inválido para este evento.",
                )
        else:
            if event.latitude is None or event.longitude is None:
                raise AppError(
                    status_code=422,
                    code="event_geolocation_unavailable",
                    message="Este evento não possui coordenadas geográficas cadastradas.",
                )

            raw_distance = haversine_distance_meters(
                payload.latitude,
                payload.longitude,
                event.latitude,
                event.longitude,
            )
            if raw_distance > MAX_CHECKIN_DISTANCE_METERS:
                raise AppError(
                    status_code=422,
                    code="outside_geofence",
                    message=(
                        "Localização fora do raio máximo permitido para check-in."
                    ),
                    details={
                        "distance_meters": math.ceil(raw_distance * 100) / 100,
                        "max_distance_meters": MAX_CHECKIN_DISTANCE_METERS,
                    },
                )
            latitude = payload.latitude
            longitude = payload.longitude
            distance_meters = round(raw_distance, 2)

        created = await self._repo.create_checkin(
            event_id=event.id,
            session_id=payload.session_id,
            method=payload.method,
            latitude=latitude,
            longitude=longitude,
            distance_meters=distance_meters,
            checked_in_at=now_utc,
        )
        return EventCheckinResponse(
            checkin_id=created.id,
            event_id=created.event_id,
            session_id=created.session_id,
            method=created.method,
            distance_meters=created.distance_meters,
            checked_in_at=created.checked_in_at,
        )
