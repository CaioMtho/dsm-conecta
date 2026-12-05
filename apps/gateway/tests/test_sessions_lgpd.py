from __future__ import annotations

from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

import pytest
from gateway.config import GatewaySettings
from gateway.main import create_app
from gateway.repositories.visitor_interactions_repo import (
    SessionDeletionResultRecord,
    SessionEventCheckinRecord,
    SessionHistoryRecord,
    SessionQuizSubmissionRecord,
    SessionTelemetryEventRecord,
)
from gateway.routers.visitor_interactions import get_sessions_service
from gateway.services.sessions_service import SessionsService
from httpx import ASGITransport, AsyncClient


class InMemorySessionsRepository:
    def __init__(self) -> None:
        self.telemetry_events: list[dict] = []
        self.event_checkins: list[dict] = []
        self.quiz_submissions: list[dict] = []
        self.contact_messages: list[dict] = []

    async def get_session_history(
        self, session_id: UUID, *, limit: int = 50
    ) -> SessionHistoryRecord:
        telemetry = [
            SessionTelemetryEventRecord(
                event_id=row["event_id"],
                timestamp=row["timestamp"],
                source=row["source"],
                category=row["category"],
                payload=row["payload"],
            )
            for row in sorted(
                (r for r in self.telemetry_events if r["session_id"] == session_id),
                key=lambda r: r["timestamp"],
                reverse=True,
            )[:limit]
        ]
        checkins = [
            SessionEventCheckinRecord(
                checkin_id=row["checkin_id"],
                event_id=row["event_id"],
                event_title=row["event_title"],
                method=row["method"],
                checked_in_at=row["checked_in_at"],
            )
            for row in sorted(
                (r for r in self.event_checkins if r["session_id"] == session_id),
                key=lambda r: r["checked_in_at"],
                reverse=True,
            )[:limit]
        ]
        quizzes = [
            SessionQuizSubmissionRecord(
                submission_id=row["submission_id"],
                dominant_profile=row["dominant_profile"],
                percentages=row["percentages"],
                submitted_at=row["submitted_at"],
            )
            for row in sorted(
                (r for r in self.quiz_submissions if r["session_id"] == session_id),
                key=lambda r: r["submitted_at"],
                reverse=True,
            )[:limit]
        ]
        return SessionHistoryRecord(
            telemetry_events=telemetry,
            event_checkins=checkins,
            quiz_submissions=quizzes,
        )

    async def delete_session_data(
        self, session_id: UUID
    ) -> SessionDeletionResultRecord:
        before_telemetry = len(self.telemetry_events)
        self.telemetry_events = [
            r for r in self.telemetry_events if r["session_id"] != session_id
        ]
        deleted_telemetry = before_telemetry - len(self.telemetry_events)

        before_checkins = len(self.event_checkins)
        self.event_checkins = [
            r for r in self.event_checkins if r["session_id"] != session_id
        ]
        deleted_checkins = before_checkins - len(self.event_checkins)

        before_quizzes = len(self.quiz_submissions)
        self.quiz_submissions = [
            r for r in self.quiz_submissions if r["session_id"] != session_id
        ]
        deleted_quizzes = before_quizzes - len(self.quiz_submissions)

        unlinked_contacts = 0
        for msg in self.contact_messages:
            if msg["session_id"] == session_id:
                msg["session_id"] = None
                unlinked_contacts += 1

        return SessionDeletionResultRecord(
            telemetry_events=deleted_telemetry,
            event_checkins=deleted_checkins,
            quiz_submissions=deleted_quizzes,
            unlinked_contact_messages=unlinked_contacts,
        )


@pytest.fixture
def sessions_repo() -> InMemorySessionsRepository:
    return InMemorySessionsRepository()


@pytest.fixture
def sessions_service(
    sessions_repo: InMemorySessionsRepository,
) -> SessionsService:
    return SessionsService(repo=sessions_repo)


@pytest.fixture
async def sessions_client(
    test_settings: GatewaySettings,
    sessions_service: SessionsService,
):
    app = create_app(settings=test_settings, init_db=False)
    app.dependency_overrides[get_sessions_service] = lambda: sessions_service
    transport = ASGITransport(app=app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        yield ac


async def test_session_history_and_lgpd_deletion_flow(
    sessions_client: AsyncClient,
    sessions_repo: InMemorySessionsRepository,
):
    session_id = uuid4()
    other_session_id = uuid4()
    now = datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)

    telemetry_event_id = uuid4()
    checkin_id = uuid4()
    event_id = uuid4()
    submission_id = uuid4()
    contact_id = uuid4()

    sessions_repo.telemetry_events.extend(
        [
            {
                "event_id": telemetry_event_id,
                "session_id": session_id,
                "timestamp": now,
                "source": "app",
                "category": "quiz_resposta",
                "payload": {"dominant_profile": "fullstack"},
            },
            {
                "event_id": uuid4(),
                "session_id": other_session_id,
                "timestamp": now,
                "source": "app",
                "category": "page_view",
                "payload": {"screen": "home"},
            },
        ]
    )
    sessions_repo.event_checkins.append(
        {
            "checkin_id": checkin_id,
            "event_id": event_id,
            "event_title": "Feira de Profissões DSM",
            "session_id": session_id,
            "method": "qr_code",
            "checked_in_at": now,
        }
    )
    sessions_repo.quiz_submissions.append(
        {
            "submission_id": submission_id,
            "session_id": session_id,
            "dominant_profile": "fullstack",
            "percentages": {
                "frontend_mobile": 25.0,
                "backend_dados": 25.0,
                "infra_iot": 12.5,
                "fullstack": 37.5,
            },
            "submitted_at": now,
        }
    )
    sessions_repo.contact_messages.append(
        {
            "id": contact_id,
            "session_id": session_id,
            "subject": "Dúvida institucional",
        }
    )

    history_resp = await sessions_client.get(
        f"/api/v1/sessions/{session_id}/history"
    )
    assert history_resp.status_code == 200
    history = history_resp.json()
    assert history["session_id"] == str(session_id)
    assert len(history["telemetry_events"]) == 1
    assert history["telemetry_events"][0]["event_id"] == str(telemetry_event_id)
    assert history["telemetry_events"][0]["payload"] == {
        "dominant_profile": "fullstack"
    }
    assert len(history["event_checkins"]) == 1
    assert history["event_checkins"][0]["checkin_id"] == str(checkin_id)
    assert history["event_checkins"][0]["event_title"] == "Feira de Profissões DSM"
    assert len(history["quiz_submissions"]) == 1
    assert history["quiz_submissions"][0]["submission_id"] == str(submission_id)
    assert history["quiz_submissions"][0]["dominant_profile"] == "fullstack"

    delete_resp = await sessions_client.delete(f"/api/v1/sessions/{session_id}")
    assert delete_resp.status_code == 200
    assert delete_resp.json() == {
        "session_id": str(session_id),
        "deleted": {
            "telemetry_events": 1,
            "event_checkins": 1,
            "quiz_submissions": 1,
            "unlinked_contact_messages": 1,
        },
    }

    assert len(sessions_repo.contact_messages) == 1
    assert sessions_repo.contact_messages[0]["id"] == contact_id
    assert sessions_repo.contact_messages[0]["session_id"] is None

    assert len(sessions_repo.telemetry_events) == 1
    assert sessions_repo.telemetry_events[0]["session_id"] == other_session_id

    after_delete_history = await sessions_client.get(
        f"/api/v1/sessions/{session_id}/history"
    )
    assert after_delete_history.status_code == 200
    assert after_delete_history.json() == {
        "session_id": str(session_id),
        "telemetry_events": [],
        "event_checkins": [],
        "quiz_submissions": [],
    }

    idempotent_delete = await sessions_client.delete(f"/api/v1/sessions/{session_id}")
    assert idempotent_delete.status_code == 200
    assert idempotent_delete.json() == {
        "session_id": str(session_id),
        "deleted": {
            "telemetry_events": 0,
            "event_checkins": 0,
            "quiz_submissions": 0,
            "unlinked_contact_messages": 0,
        },
    }


async def test_session_history_respects_limit_and_validates_bounds(
    sessions_client: AsyncClient,
    sessions_repo: InMemorySessionsRepository,
):
    session_id = uuid4()
    base = datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)
    for idx in range(5):
        sessions_repo.telemetry_events.append(
            {
                "event_id": uuid4(),
                "session_id": session_id,
                "timestamp": base + timedelta(minutes=idx),
                "source": "app",
                "category": "view",
                "payload": {"index": idx},
            }
        )

    limited_resp = await sessions_client.get(
        f"/api/v1/sessions/{session_id}/history?limit=2"
    )
    assert limited_resp.status_code == 200
    items = limited_resp.json()["telemetry_events"]
    assert len(items) == 2
    assert items[0]["payload"]["index"] == 4
    assert items[1]["payload"]["index"] == 3

    for bad_query in ("limit=0", "limit=201", "limit=-5"):
        bad_resp = await sessions_client.get(
            f"/api/v1/sessions/{session_id}/history?{bad_query}"
        )
        assert bad_resp.status_code == 422
        assert bad_resp.json()["error"]["code"] == "validation_error"

    bad_uuid = await sessions_client.delete("/api/v1/sessions/not-a-uuid")
    assert bad_uuid.status_code == 422
    assert bad_uuid.json()["error"]["code"] == "validation_error"
