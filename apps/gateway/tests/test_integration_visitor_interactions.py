from __future__ import annotations

import math
import os
from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

import asyncpg
import pytest
from gateway.config import GatewaySettings
from gateway.main import create_app
from gateway.services.checkin_service import EARTH_RADIUS_METERS
from gateway.services.quiz_profiles import QUIZ_DISCLAIMER
from httpx import ASGITransport, AsyncClient


def _integration_dsn() -> str:
    return os.getenv(
        "TEST_DATABASE_URL",
        os.getenv(
            "DATABASE_URL",
            "postgresql://dsm_user:dsm_password@127.0.0.1:5432/dsm_conecta",
        ),
    )


async def _ensure_db_reachable(dsn: str) -> None:
    try:
        conn = await asyncpg.connect(dsn, timeout=2.0)
        await conn.close()
    except (OSError, asyncpg.PostgresError, TimeoutError) as exc:
        if os.getenv("CI_REQUIRE_INTEGRATION") == "1":
            pytest.fail(f"TimescaleDB indisponível em CI_REQUIRE_INTEGRATION=1: {exc}")
        pytest.skip(f"TimescaleDB indisponível localmente: {exc}")


@pytest.mark.integration
async def test_visitor_interactions_and_lgpd_end_to_end_against_timescaledb():
    dsn = _integration_dsn()
    await _ensure_db_reachable(dsn)

    settings = GatewaySettings(
        database_url=dsn,
        jwt_secret="integration-test-jwt-secret-key-min-32-bytes",
        require_https_admin=False,
    )
    app = create_app(settings=settings, init_db=True)

    session_id = uuid4()
    other_session_id = uuid4()
    telemetry_event_id = uuid4()
    question_ids: list[UUID] = []
    preexisting_published_question_ids: list[UUID] = []
    event_id: UUID | None = None
    contact_id: UUID | None = None

    async with app.router.lifespan_context(app):
        pool = app.state.db_pool
        try:
            archived_rows = await pool.fetch(
                "UPDATE quiz_questions SET status = 'arquivado' "
                "WHERE status = 'publicado' RETURNING id"
            )
            preexisting_published_question_ids.extend(
                row["id"] for row in archived_rows
            )

            q1_id = await pool.fetchval(
                "INSERT INTO quiz_questions (prompt, display_order, status) "
                "VALUES ($1, 1, 'publicado') RETURNING id",
                f"Questão IT 1 {uuid4().hex[:6]}",
            )
            q2_id = await pool.fetchval(
                "INSERT INTO quiz_questions (prompt, display_order, status) "
                "VALUES ($1, 2, 'publicado') RETURNING id",
                f"Questão IT 2 {uuid4().hex[:6]}",
            )
            question_ids.extend([q1_id, q2_id])

            o1_id = await pool.fetchval(
                "INSERT INTO quiz_options "
                "(question_id, label, display_order, weight_frontend_mobile, "
                "weight_backend_dados, weight_infra_iot, weight_fullstack) "
                "VALUES ($1, 'Opção A', 1, 2, 4, 1, 3) RETURNING id",
                q1_id,
            )
            o2_id = await pool.fetchval(
                "INSERT INTO quiz_options "
                "(question_id, label, display_order, weight_frontend_mobile, "
                "weight_backend_dados, weight_infra_iot, weight_fullstack) "
                "VALUES ($1, 'Opção B', 1, 2, 0, 1, 3) RETURNING id",
                q2_id,
            )

            now = datetime.now(UTC)
            qr_token = f"IT-QR-{uuid4().hex[:12]}"
            event_id = await pool.fetchval(
                "INSERT INTO events "
                "(title, description, event_type, location_name, latitude, longitude, "
                "starts_at, ends_at, qr_token, status) "
                "VALUES ($1, $2, 'feira', 'Fatec DSM', -23.66, -46.73, $3, $4, $5, 'publicado') "
                "RETURNING id",
                "Feira Integrada DSM",
                "Evento de teste de integração",
                now - timedelta(hours=1),
                now + timedelta(hours=1),
                qr_token,
            )

            await pool.execute(
                "INSERT INTO telemetry_events "
                "(event_id, timestamp, session_id, source, category, payload) "
                "VALUES ($1, $2, $3, 'app', 'quiz_resposta', $4::jsonb)",
                telemetry_event_id,
                now,
                session_id,
                '{"origin":"integration_test"}',
            )

            transport = ASGITransport(app=app, raise_app_exceptions=False)
            async with AsyncClient(
                transport=transport, base_url="http://testserver"
            ) as ac:
                contact_resp = await ac.post(
                    "/api/v1/contact-messages",
                    json={
                        "session_id": str(session_id),
                        "sender_name": "Visitante Integração",
                        "sender_email": "visitante.it@example.com",
                        "subject": "Dúvida integração",
                        "message": "Mensagem de dúvida enviada no teste de integração.",
                    },
                )
                assert contact_resp.status_code == 201
                contact_id = UUID(contact_resp.json()["id"])
                assert contact_resp.json()["status"] == "received"

                quiz_resp = await ac.post(
                    "/api/v1/quiz/submissions",
                    json={
                        "session_id": str(session_id),
                        "answers": [
                            {"question_id": str(q1_id), "option_id": str(o1_id)},
                            {"question_id": str(q2_id), "option_id": str(o2_id)},
                        ],
                    },
                )
                assert quiz_resp.status_code == 201
                quiz_body = quiz_resp.json()
                assert quiz_body["dominant_profile"] == "fullstack"
                assert quiz_body["scores"] == {
                    "frontend_mobile": 4,
                    "backend_dados": 4,
                    "infra_iot": 2,
                    "fullstack": 6,
                }
                assert quiz_body["percentages"] == {
                    "frontend_mobile": 25.0,
                    "backend_dados": 25.0,
                    "infra_iot": 12.5,
                    "fullstack": 37.5,
                }
                assert quiz_body["disclaimer"] == QUIZ_DISCLAIMER

                bad_qr = await ac.post(
                    f"/api/v1/events/{event_id}/check-in",
                    json={
                        "session_id": str(session_id),
                        "method": "qr_code",
                        "qr_token": "INVALID-TOKEN",
                    },
                )
                assert bad_qr.status_code == 400
                assert bad_qr.json()["error"]["code"] == "invalid_qr_token"

                far_lat = -23.66 + math.degrees(150.1 / EARTH_RADIUS_METERS)
                far_geo = await ac.post(
                    f"/api/v1/events/{event_id}/check-in",
                    json={
                        "session_id": str(session_id),
                        "method": "geolocation",
                        "latitude": far_lat,
                        "longitude": -46.73,
                    },
                )
                assert far_geo.status_code == 422
                assert far_geo.json()["error"]["code"] == "outside_geofence"
                assert far_geo.json()["error"]["details"] == {
                    "distance_meters": 150.1,
                    "max_distance_meters": 150.0,
                }

                ok_geo = await ac.post(
                    f"/api/v1/events/{event_id}/check-in",
                    json={
                        "session_id": str(session_id),
                        "method": "geolocation",
                        "latitude": -23.66,
                        "longitude": -46.73,
                    },
                )
                assert ok_geo.status_code == 201
                assert ok_geo.json()["distance_meters"] == 0.0

                dup_checkin = await ac.post(
                    f"/api/v1/events/{event_id}/check-in",
                    json={
                        "session_id": str(session_id),
                        "method": "qr_code",
                        "qr_token": qr_token,
                    },
                )
                assert dup_checkin.status_code == 409
                assert dup_checkin.json()["error"]["code"] == "duplicate_checkin"

                ok_qr = await ac.post(
                    f"/api/v1/events/{event_id}/check-in",
                    json={
                        "session_id": str(other_session_id),
                        "method": "qr_code",
                        "qr_token": qr_token,
                    },
                )
                assert ok_qr.status_code == 201
                assert ok_qr.json()["distance_meters"] is None

                history_before = await ac.get(
                    f"/api/v1/sessions/{session_id}/history?limit=50"
                )
                assert history_before.status_code == 200
                hb = history_before.json()
                assert len(hb["telemetry_events"]) == 1
                assert hb["telemetry_events"][0]["payload"] == {
                    "origin": "integration_test"
                }
                assert len(hb["event_checkins"]) == 1
                assert hb["event_checkins"][0]["event_title"] == "Feira Integrada DSM"
                assert len(hb["quiz_submissions"]) == 1
                assert hb["quiz_submissions"][0]["dominant_profile"] == "fullstack"

                deleted = await ac.delete(f"/api/v1/sessions/{session_id}")
                assert deleted.status_code == 200
                assert deleted.json() == {
                    "session_id": str(session_id),
                    "deleted": {
                        "telemetry_events": 1,
                        "event_checkins": 1,
                        "quiz_submissions": 1,
                        "unlinked_contact_messages": 1,
                    },
                }

                persisted_contact = await pool.fetchrow(
                    "SELECT id, session_id, subject FROM contact_messages WHERE id = $1",
                    contact_id,
                )
                assert persisted_contact is not None
                assert persisted_contact["session_id"] is None
                assert persisted_contact["subject"] == "Dúvida integração"

                history_after = await ac.get(
                    f"/api/v1/sessions/{session_id}/history"
                )
                assert history_after.status_code == 200
                assert history_after.json() == {
                    "session_id": str(session_id),
                    "telemetry_events": [],
                    "event_checkins": [],
                    "quiz_submissions": [],
                }

                deleted_again = await ac.delete(f"/api/v1/sessions/{session_id}")
                assert deleted_again.status_code == 200
                assert deleted_again.json()["deleted"] == {
                    "telemetry_events": 0,
                    "event_checkins": 0,
                    "quiz_submissions": 0,
                    "unlinked_contact_messages": 0,
                }
        finally:
            await pool.execute(
                "DELETE FROM telemetry_events WHERE session_id = ANY($1::uuid[])",
                [session_id, other_session_id],
            )
            await pool.execute(
                "DELETE FROM event_checkins WHERE session_id = ANY($1::uuid[])",
                [session_id, other_session_id],
            )
            await pool.execute(
                "DELETE FROM quiz_submissions WHERE session_id = ANY($1::uuid[])",
                [session_id, other_session_id],
            )
            if contact_id is not None:
                await pool.execute(
                    "DELETE FROM contact_messages WHERE id = $1", contact_id
                )
            if event_id is not None:
                await pool.execute("DELETE FROM events WHERE id = $1", event_id)
            if question_ids:
                await pool.execute(
                    "DELETE FROM quiz_questions WHERE id = ANY($1::uuid[])",
                    question_ids,
                )
            if preexisting_published_question_ids:
                await pool.execute(
                    "UPDATE quiz_questions SET status = 'publicado' "
                    "WHERE id = ANY($1::uuid[])",
                    preexisting_published_question_ids,
                )
