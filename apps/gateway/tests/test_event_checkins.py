from __future__ import annotations

import math
from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

import pytest
from gateway.config import GatewaySettings
from gateway.errors import AppError
from gateway.main import create_app
from gateway.repositories.visitor_interactions_repo import (
    EventCheckinCreatedRecord,
    EventForCheckinRecord,
)
from gateway.routers.visitor_interactions import get_checkin_service
from gateway.services.checkin_service import (
    EARTH_RADIUS_METERS,
    MAX_CHECKIN_DISTANCE_METERS,
    EventCheckinService,
    haversine_distance_meters,
)
from httpx import ASGITransport, AsyncClient


class FakeClock:
    def __init__(self, current: datetime) -> None:
        self.current = current

    def __call__(self) -> datetime:
        return self.current


class InMemoryEventCheckinsRepository:
    def __init__(self) -> None:
        self.events: dict[UUID, EventForCheckinRecord] = {}
        self.checkins: dict[tuple[UUID, UUID], dict] = {}

    def add_event(
        self,
        *,
        event_id: UUID | None = None,
        status: str = "publicado",
        starts_at: datetime | None = None,
        ends_at: datetime | None = None,
        qr_token: str = "QR-DSM-2026-VALID",
        latitude: float | None = -23.66,
        longitude: float | None = -46.73,
    ) -> EventForCheckinRecord:
        eid = event_id or uuid4()
        start = starts_at or datetime(2026, 11, 22, 14, 0, 0, tzinfo=UTC)
        end = ends_at or datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)
        record = EventForCheckinRecord(
            id=eid,
            status=status,
            starts_at=start,
            ends_at=end,
            qr_token=qr_token,
            latitude=latitude,
            longitude=longitude,
        )
        self.events[eid] = record
        return record

    async def get_event_for_checkin(
        self, event_id: UUID
    ) -> EventForCheckinRecord | None:
        return self.events.get(event_id)

    async def create_checkin(
        self,
        *,
        event_id: UUID,
        session_id: UUID,
        method: str,
        latitude: float | None,
        longitude: float | None,
        distance_meters: float | None,
        checked_in_at: datetime,
    ) -> EventCheckinCreatedRecord:
        key = (session_id, event_id)
        if key in self.checkins:
            raise AppError(
                status_code=409,
                code="duplicate_checkin",
                message="Presença já registrada para esta sessão neste evento.",
            )
        checkin_id = uuid4()
        self.checkins[key] = {
            "id": checkin_id,
            "event_id": event_id,
            "session_id": session_id,
            "method": method,
            "latitude": latitude,
            "longitude": longitude,
            "distance_meters": distance_meters,
            "checked_in_at": checked_in_at,
        }
        return EventCheckinCreatedRecord(
            id=checkin_id,
            event_id=event_id,
            session_id=session_id,
            method=method,
            distance_meters=distance_meters,
            checked_in_at=checked_in_at,
        )


def _offset_latitude_for_meters(base_lat: float, meters: float) -> float:
    return base_lat + math.degrees(meters / EARTH_RADIUS_METERS)


@pytest.fixture
def fake_clock() -> FakeClock:
    return FakeClock(datetime(2026, 11, 22, 15, 0, 0, tzinfo=UTC))


@pytest.fixture
def checkins_repo() -> InMemoryEventCheckinsRepository:
    return InMemoryEventCheckinsRepository()


@pytest.fixture
def checkin_service(
    checkins_repo: InMemoryEventCheckinsRepository,
    fake_clock: FakeClock,
) -> EventCheckinService:
    return EventCheckinService(repo=checkins_repo, clock=fake_clock)


@pytest.fixture
async def checkin_client(
    test_settings: GatewaySettings,
    checkin_service: EventCheckinService,
):
    app = create_app(settings=test_settings, init_db=False)
    app.dependency_overrides[get_checkin_service] = lambda: checkin_service
    transport = ASGITransport(app=app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        yield ac


def test_haversine_formula_accuracy_and_constants():
    assert EARTH_RADIUS_METERS == 6371000.0
    assert MAX_CHECKIN_DISTANCE_METERS == 150.0

    assert haversine_distance_meters(-23.66, -46.73, -23.66, -46.73) == 0.0

    quarter_meridian = haversine_distance_meters(0.0, 0.0, 90.0, 0.0)
    assert math.isclose(
        quarter_meridian,
        EARTH_RADIUS_METERS * math.pi / 2.0,
        rel_tol=1e-12,
    )

    antipodal = haversine_distance_meters(0.0, 0.0, 0.0, 180.0)
    assert math.isclose(
        antipodal,
        EARTH_RADIUS_METERS * math.pi,
        rel_tol=1e-12,
    )

    for expected_meters in (0.0, 149.9, 150.0, 150.1):
        target_lat = _offset_latitude_for_meters(-23.66, expected_meters)
        computed = haversine_distance_meters(-23.66, -46.73, target_lat, -46.73)
        assert math.isclose(computed, expected_meters, abs_tol=1e-6)


@pytest.mark.parametrize("distance_m", [0.0, 149.9, 150.0])
async def test_geolocation_checkin_rn04_accepts_distances_up_to_150m(
    checkin_client: AsyncClient,
    checkins_repo: InMemoryEventCheckinsRepository,
    distance_m: float,
):
    event = checkins_repo.add_event(latitude=-23.66, longitude=-46.73)
    session_id = uuid4()
    visitor_lat = _offset_latitude_for_meters(-23.66, distance_m)

    resp = await checkin_client.post(
        f"/api/v1/events/{event.id}/check-in",
        json={
            "session_id": str(session_id),
            "method": "geolocation",
            "latitude": visitor_lat,
            "longitude": -46.73,
        },
    )

    assert resp.status_code == 201
    body = resp.json()
    assert UUID(body["checkin_id"]) == checkins_repo.checkins[(session_id, event.id)]["id"]
    assert body["event_id"] == str(event.id)
    assert body["session_id"] == str(session_id)
    assert body["method"] == "geolocation"
    assert body["distance_meters"] == pytest.approx(distance_m, abs=0.01)
    assert datetime.fromisoformat(body["checked_in_at"]) == datetime(
        2026, 11, 22, 15, 0, 0, tzinfo=UTC
    )


async def test_geolocation_checkin_rn04_rejects_150_1m_with_details(
    checkin_client: AsyncClient,
    checkins_repo: InMemoryEventCheckinsRepository,
):
    event = checkins_repo.add_event(latitude=-23.66, longitude=-46.73)
    visitor_lat = _offset_latitude_for_meters(-23.66, 150.1)

    resp = await checkin_client.post(
        f"/api/v1/events/{event.id}/check-in",
        json={
            "session_id": str(uuid4()),
            "method": "geolocation",
            "latitude": visitor_lat,
            "longitude": -46.73,
        },
    )

    assert resp.status_code == 422
    err = resp.json()["error"]
    assert err["code"] == "outside_geofence"
    assert err["details"] == {
        "distance_meters": 150.1,
        "max_distance_meters": 150.0,
    }


async def test_geolocation_checkin_rounds_up_boundary_overage_in_details(
    checkin_client: AsyncClient,
    checkins_repo: InMemoryEventCheckinsRepository,
):
    event = checkins_repo.add_event(latitude=-23.66, longitude=-46.73)
    visitor_lat = _offset_latitude_for_meters(-23.66, 150.002)

    resp = await checkin_client.post(
        f"/api/v1/events/{event.id}/check-in",
        json={
            "session_id": str(uuid4()),
            "method": "geolocation",
            "latitude": visitor_lat,
            "longitude": -46.73,
        },
    )

    assert resp.status_code == 422
    err = resp.json()["error"]
    assert err["code"] == "outside_geofence"
    assert err["details"] == {
        "distance_meters": 150.01,
        "max_distance_meters": 150.0,
    }


async def test_checkin_service_rejects_naive_datetime_from_clock(
    checkins_repo: InMemoryEventCheckinsRepository,
):
    from gateway.schemas.visitor_interactions import QrCodeCheckinRequest

    event = checkins_repo.add_event()
    naive_clock = FakeClock(datetime(2026, 11, 22, 15, 0, 0))  # noqa: DTZ001
    service = EventCheckinService(repo=checkins_repo, clock=naive_clock)

    with pytest.raises(ValueError, match="timezone-aware"):
        await service.register_checkin(
            event_id=event.id,
            payload=QrCodeCheckinRequest(
                session_id=uuid4(),
                method="qr_code",
                qr_token=event.qr_token,
            ),
        )


async def test_geolocation_checkin_rejects_event_without_coordinates(
    checkin_client: AsyncClient,
    checkins_repo: InMemoryEventCheckinsRepository,
):
    event = checkins_repo.add_event(latitude=None, longitude=None)

    resp = await checkin_client.post(
        f"/api/v1/events/{event.id}/check-in",
        json={
            "session_id": str(uuid4()),
            "method": "geolocation",
            "latitude": -23.66,
            "longitude": -46.73,
        },
    )

    assert resp.status_code == 422
    assert resp.json()["error"]["code"] == "event_geolocation_unavailable"


@pytest.mark.parametrize(
    ("offset", "expected_status", "expected_code"),
    [
        (timedelta(seconds=-1), 422, "event_outside_time_window"),
        (timedelta(seconds=0), 201, None),
    ],
)
async def test_checkin_rn03_start_boundary(
    checkin_client: AsyncClient,
    checkins_repo: InMemoryEventCheckinsRepository,
    fake_clock: FakeClock,
    offset: timedelta,
    expected_status: int,
    expected_code: str | None,
):
    starts_at = datetime(2026, 11, 22, 14, 0, 0, tzinfo=UTC)
    ends_at = datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)
    event = checkins_repo.add_event(starts_at=starts_at, ends_at=ends_at)
    fake_clock.current = starts_at + offset

    resp = await checkin_client.post(
        f"/api/v1/events/{event.id}/check-in",
        json={
            "session_id": str(uuid4()),
            "method": "qr_code",
            "qr_token": event.qr_token,
        },
    )

    assert resp.status_code == expected_status
    if expected_code is not None:
        assert resp.json()["error"]["code"] == expected_code


@pytest.mark.parametrize(
    ("offset", "expected_status", "expected_code"),
    [
        (timedelta(seconds=0), 201, None),
        (timedelta(seconds=1), 422, "event_outside_time_window"),
    ],
)
async def test_checkin_rn03_end_boundary(
    checkin_client: AsyncClient,
    checkins_repo: InMemoryEventCheckinsRepository,
    fake_clock: FakeClock,
    offset: timedelta,
    expected_status: int,
    expected_code: str | None,
):
    starts_at = datetime(2026, 11, 22, 14, 0, 0, tzinfo=UTC)
    ends_at = datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)
    event = checkins_repo.add_event(starts_at=starts_at, ends_at=ends_at)
    fake_clock.current = ends_at + offset

    resp = await checkin_client.post(
        f"/api/v1/events/{event.id}/check-in",
        json={
            "session_id": str(uuid4()),
            "method": "qr_code",
            "qr_token": event.qr_token,
        },
    )

    assert resp.status_code == expected_status
    if expected_code is not None:
        assert resp.json()["error"]["code"] == expected_code


async def test_qr_code_checkin_valid_invalid_and_non_ascii_token(
    checkin_client: AsyncClient,
    checkins_repo: InMemoryEventCheckinsRepository,
):
    event = checkins_repo.add_event(qr_token="TOKEN-SECRETO-2026")
    session_id = uuid4()

    invalid_resp = await checkin_client.post(
        f"/api/v1/events/{event.id}/check-in",
        json={
            "session_id": str(session_id),
            "method": "qr_code",
            "qr_token": "TOKEN-ERRADO",
        },
    )
    assert invalid_resp.status_code == 400
    assert invalid_resp.json()["error"]["code"] == "invalid_qr_token"

    non_ascii_resp = await checkin_client.post(
        f"/api/v1/events/{event.id}/check-in",
        json={
            "session_id": str(session_id),
            "method": "qr_code",
            "qr_token": "TOKEN-INVÁLIDO-Ç",
        },
    )
    assert non_ascii_resp.status_code == 400
    assert non_ascii_resp.json()["error"]["code"] == "invalid_qr_token"

    valid_resp = await checkin_client.post(
        f"/api/v1/events/{event.id}/check-in",
        json={
            "session_id": str(session_id),
            "method": "qr_code",
            "qr_token": "TOKEN-SECRETO-2026",
        },
    )
    assert valid_resp.status_code == 201
    body = valid_resp.json()
    assert body["event_id"] == str(event.id)
    assert body["session_id"] == str(session_id)
    assert body["method"] == "qr_code"
    assert body["distance_meters"] is None


async def test_checkin_rn05_duplicate_returns_409(
    checkin_client: AsyncClient,
    checkins_repo: InMemoryEventCheckinsRepository,
):
    event = checkins_repo.add_event(latitude=-23.66, longitude=-46.73)
    session_id = uuid4()

    first = await checkin_client.post(
        f"/api/v1/events/{event.id}/check-in",
        json={
            "session_id": str(session_id),
            "method": "qr_code",
            "qr_token": event.qr_token,
        },
    )
    assert first.status_code == 201

    second = await checkin_client.post(
        f"/api/v1/events/{event.id}/check-in",
        json={
            "session_id": str(session_id),
            "method": "geolocation",
            "latitude": -23.66,
            "longitude": -46.73,
        },
    )
    assert second.status_code == 409
    assert second.json()["error"]["code"] == "duplicate_checkin"


async def test_checkin_validation_order_and_unpublished_or_missing_event(
    checkin_client: AsyncClient,
    checkins_repo: InMemoryEventCheckinsRepository,
    fake_clock: FakeClock,
):
    missing_resp = await checkin_client.post(
        f"/api/v1/events/{uuid4()}/check-in",
        json={
            "session_id": str(uuid4()),
            "method": "qr_code",
            "qr_token": "qualquer",
        },
    )
    assert missing_resp.status_code == 404
    assert missing_resp.json()["error"]["code"] == "resource_not_found"

    draft_event = checkins_repo.add_event(status="rascunho")
    fake_clock.current = draft_event.starts_at - timedelta(hours=1)
    draft_resp = await checkin_client.post(
        f"/api/v1/events/{draft_event.id}/check-in",
        json={
            "session_id": str(uuid4()),
            "method": "qr_code",
            "qr_token": "errado",
        },
    )
    assert draft_resp.status_code == 404
    assert draft_resp.json()["error"]["code"] == "resource_not_found"

    published_event = checkins_repo.add_event(status="publicado")
    fake_clock.current = published_event.ends_at + timedelta(minutes=1)
    outside_window_bad_qr = await checkin_client.post(
        f"/api/v1/events/{published_event.id}/check-in",
        json={
            "session_id": str(uuid4()),
            "method": "qr_code",
            "qr_token": "errado",
        },
    )
    assert outside_window_bad_qr.status_code == 422
    assert outside_window_bad_qr.json()["error"]["code"] == "event_outside_time_window"


@pytest.mark.parametrize(
    "payload",
    [
        {"session_id": str(uuid4()), "method": "nfc", "qr_token": "abc"},
        {"session_id": str(uuid4()), "method": "qr_code"},
        {
            "session_id": str(uuid4()),
            "method": "geolocation",
            "latitude": 91.0,
            "longitude": -46.73,
        },
        {
            "session_id": str(uuid4()),
            "method": "geolocation",
            "latitude": -23.66,
            "longitude": -181.0,
        },
    ],
)
async def test_checkin_discriminated_union_schema_validation(
    checkin_client: AsyncClient,
    payload: dict,
):
    resp = await checkin_client.post(
        f"/api/v1/events/{uuid4()}/check-in",
        json=payload,
    )
    assert resp.status_code == 422
    assert resp.json()["error"]["code"] == "validation_error"
