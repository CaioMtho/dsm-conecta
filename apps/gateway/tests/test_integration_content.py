from __future__ import annotations

import os
from datetime import UTC, datetime, timedelta
from uuid import uuid4

import asyncpg
import pytest
from gateway.config import GatewaySettings
from gateway.main import create_app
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
async def test_public_and_admin_content_workflow_against_timescaledb():
    dsn = _integration_dsn()
    await _ensure_db_reachable(dsn)

    settings = GatewaySettings(
        database_url=dsn,
        jwt_secret="integration-content-jwt-secret-min-32-bytes",
        require_https_admin=False,
    )
    app = create_app(settings=settings, init_db=True)
    suffix = uuid4().hex[:8]
    editor_email = f"it-content-editor-{suffix}@fatec.sp.gov.br"
    created_ids: dict[str, list[str]] = {
        "course_info": [],
        "curriculum_subjects": [],
        "projects": [],
        "testimonials": [],
        "events": [],
        "faqs": [],
        "quiz_questions": [],
        "contact_messages": [],
    }

    async with app.router.lifespan_context(app):
        pool = app.state.db_pool
        try:
            transport = ASGITransport(app=app, raise_app_exceptions=False)
            async with AsyncClient(
                transport=transport, base_url="http://testserver"
            ) as ac:
                coord_login = await ac.post(
                    "/api/v1/auth/login",
                    json={
                        "email": settings.admin_initial_email,
                        "password": settings.admin_initial_password.get_secret_value(),
                    },
                )
                assert coord_login.status_code == 200
                coord_headers = {
                    "Authorization": f"Bearer {coord_login.json()['access_token']}"
                }
                coord_id = coord_login.json()["user"]["id"]

                create_editor = await ac.post(
                    "/api/v1/admin/users",
                    headers=coord_headers,
                    json={
                        "email": editor_email,
                        "name": "Editor Conteúdo IT",
                        "password": "EditorPassword@2026",
                        "role": "editor",
                    },
                )
                assert create_editor.status_code == 201
                editor_login = await ac.post(
                    "/api/v1/auth/login",
                    json={"email": editor_email, "password": "EditorPassword@2026"},
                )
                assert editor_login.status_code == 200
                editor_headers = {
                    "Authorization": f"Bearer {editor_login.json()['access_token']}"
                }

                slug = f"dsm-it-{suffix}"
                course_resp = await ac.post(
                    "/api/v1/admin/course",
                    headers=editor_headers,
                    json={
                        "slug": slug,
                        "title": "DSM Integração",
                        "summary": "Resumo",
                        "graduate_profile": "Perfil",
                        "duration_semesters": 6,
                        "shifts": ["Noturno"],
                        "admission_forms": ["Vestibular"],
                        "status": "rascunho",
                    },
                )
                assert course_resp.status_code == 201
                course_id = course_resp.json()["id"]
                created_ids["course_info"].append(course_id)

                dup_slug = await ac.post(
                    "/api/v1/admin/course",
                    headers=coord_headers,
                    json={
                        "slug": slug,
                        "title": "Duplicado",
                        "summary": "S",
                        "graduate_profile": "P",
                        "duration_semesters": 6,
                        "shifts": [],
                        "admission_forms": [],
                    },
                )
                assert dup_slug.status_code == 409

                pub_course = await ac.patch(
                    f"/api/v1/admin/course/{course_id}/status",
                    headers=coord_headers,
                    json={"status": "publicado"},
                )
                assert pub_course.status_code == 200
                assert pub_course.json()["approved_by"] == coord_id
                assert pub_course.json()["approved_at"] is not None

                public_course = await ac.get("/api/v1/course")
                assert public_course.status_code == 200
                assert public_course.json()["id"] == course_id

                proj_resp = await ac.post(
                    "/api/v1/admin/projects",
                    headers=coord_headers,
                    json={
                        "title": f"Projeto IT {suffix}",
                        "summary": "Resumo",
                        "description": "Descrição",
                        "technologies": [f"Tech{suffix}", "FastAPI"],
                        "semester_label": "4º Sem",
                        "authors": ["Aluno 1"],
                        "status": "publicado",
                    },
                )
                assert proj_resp.status_code == 201
                proj_id = proj_resp.json()["id"]
                created_ids["projects"].append(proj_id)

                proj_filter = await ac.get(
                    f"/api/v1/projects?technology=tech{suffix.upper()}"
                )
                assert proj_filter.status_code == 200
                assert any(i["id"] == proj_id for i in proj_filter.json()["items"])

                demote_proj = await ac.put(
                    f"/api/v1/admin/projects/{proj_id}",
                    headers=editor_headers,
                    json={
                        "title": f"Projeto IT Editado {suffix}",
                        "summary": "Resumo",
                        "description": "Descrição",
                        "technologies": [f"Tech{suffix}"],
                        "semester_label": "4º Sem",
                        "authors": ["Aluno 1"],
                    },
                )
                assert demote_proj.status_code == 200
                assert demote_proj.json()["status"] == "pendente_aprovacao"
                assert demote_proj.json()["approved_by"] is None
                assert (await ac.get(f"/api/v1/projects/{proj_id}")).status_code == 404

                now = datetime.now(UTC)
                ev_resp = await ac.post(
                    "/api/v1/admin/events",
                    headers=coord_headers,
                    json={
                        "title": f"Feira IT {suffix}",
                        "description": "Descrição",
                        "event_type": "feira",
                        "location_name": "Campus",
                        "latitude": -20.5386,
                        "longitude": -47.4008,
                        "starts_at": (now + timedelta(days=3)).isoformat(),
                        "ends_at": (now + timedelta(days=3, hours=2)).isoformat(),
                        "status": "publicado",
                    },
                )
                assert ev_resp.status_code == 201
                ev_data = ev_resp.json()
                created_ids["events"].append(ev_data["id"])
                assert ev_data["qr_token"]

                pub_ev = await ac.get(f"/api/v1/events/{ev_data['id']}")
                assert pub_ev.status_code == 200
                assert "qr_token" not in pub_ev.json()

                quiz_resp = await ac.post(
                    "/api/v1/admin/quiz/questions",
                    headers=coord_headers,
                    json={
                        "prompt": f"Pergunta IT {suffix}",
                        "display_order": 1,
                        "status": "publicado",
                        "options": [
                            {
                                "label": "Frontend",
                                "display_order": 1,
                                "weight_frontend_mobile": 3,
                            },
                            {
                                "label": "Backend",
                                "display_order": 2,
                                "weight_backend_dados": 3,
                            },
                        ],
                    },
                )
                assert quiz_resp.status_code == 201
                quiz_id = quiz_resp.json()["id"]
                created_ids["quiz_questions"].append(quiz_id)
                assert len(quiz_resp.json()["options"]) == 2

                quiz_put = await ac.put(
                    f"/api/v1/admin/quiz/questions/{quiz_id}",
                    headers=coord_headers,
                    json={
                        "prompt": f"Pergunta IT Atualizada {suffix}",
                        "display_order": 1,
                        "options": [
                            {
                                "label": "Infra IoT",
                                "display_order": 1,
                                "weight_infra_iot": 4,
                            },
                            {
                                "label": "Fullstack",
                                "display_order": 2,
                                "weight_fullstack": 4,
                            },
                        ],
                    },
                )
                assert quiz_put.status_code == 200
                assert [o["label"] for o in quiz_put.json()["options"]] == [
                    "Infra IoT",
                    "Fullstack",
                ]

                pub_quiz = await ac.get("/api/v1/quiz/questions")
                assert pub_quiz.status_code == 200
                matched = [q for q in pub_quiz.json() if q["id"] == quiz_id]
                assert len(matched) == 1
                for opt in matched[0]["options"]:
                    assert set(opt.keys()) == {"id", "label", "display_order"}

                msg_id = await pool.fetchval(
                    "INSERT INTO contact_messages (sender_name, sender_email, subject, message) "
                    "VALUES ($1, $2, $3, $4) RETURNING id",
                    "Visitante IT",
                    "visitante@example.com",
                    f"Assunto {suffix}",
                    "Tenho uma dúvida.",
                )
                created_ids["contact_messages"].append(str(msg_id))

                resolved_msg = await ac.patch(
                    f"/api/v1/admin/contact-messages/{msg_id}/resolve",
                    headers=editor_headers,
                    json={"is_resolved": True},
                )
                assert resolved_msg.status_code == 200
                assert resolved_msg.json()["is_resolved"] is True
                assert resolved_msg.json()["resolved_by"] is not None
                assert resolved_msg.json()["resolved_at"] is not None
        finally:
            for table, ids in created_ids.items():
                for rec_id in ids:
                    await pool.execute(f"DELETE FROM {table} WHERE id = $1", rec_id)
            await pool.execute(
                "DELETE FROM admin_users WHERE email = $1", editor_email
            )
