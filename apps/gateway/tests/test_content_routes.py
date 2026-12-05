from __future__ import annotations

from datetime import UTC, datetime, timedelta
from uuid import uuid4

import pytest
from gateway.config import GatewaySettings
from gateway.dependencies import get_auth_service
from gateway.main import create_app
from gateway.services.auth_service import AuthService
from gateway.services.content_service import ContentService, get_content_service
from httpx import ASGITransport, AsyncClient

from ._content_fakes import InMemoryContentRepository


@pytest.fixture
def content_repo() -> InMemoryContentRepository:
    return InMemoryContentRepository()


@pytest.fixture
def content_service(content_repo: InMemoryContentRepository) -> ContentService:
    return ContentService(repo=content_repo)


@pytest.fixture
async def content_app(seeded_app, content_service: ContentService):
    seeded_app.dependency_overrides[get_content_service] = lambda: content_service
    return seeded_app


@pytest.fixture
async def content_client(content_app):
    transport = ASGITransport(app=content_app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        yield ac


async def _login_headers(client: AsyncClient, email: str, password: str) -> dict[str, str]:
    resp = await client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": password},
    )
    assert resp.status_code == 200, resp.text
    return {"Authorization": f"Bearer {resp.json()['access_token']}"}


async def _auth_headers_pair(
    client: AsyncClient, test_settings: GatewaySettings
) -> tuple[dict[str, str], dict[str, str], str]:
    coord_resp = await client.post(
        "/api/v1/auth/login",
        json={
            "email": test_settings.admin_initial_email,
            "password": test_settings.admin_initial_password.get_secret_value(),
        },
    )
    assert coord_resp.status_code == 200
    coord_data = coord_resp.json()
    coord_headers = {"Authorization": f"Bearer {coord_data['access_token']}"}

    create_editor = await client.post(
        "/api/v1/admin/users",
        headers=coord_headers,
        json={
            "email": "editor.content@fatec.sp.gov.br",
            "name": "Editor Conteúdo",
            "password": "EditorPassword@2026",
            "role": "editor",
        },
    )
    assert create_editor.status_code == 201
    editor_headers = await _login_headers(
        client, "editor.content@fatec.sp.gov.br", "EditorPassword@2026"
    )
    return coord_headers, editor_headers, coord_data["user"]["id"]


def _sample_payloads() -> dict[str, tuple[dict, dict]]:
    starts = (datetime.now(UTC) + timedelta(days=2)).isoformat()
    ends = (datetime.now(UTC) + timedelta(days=2, hours=3)).isoformat()
    return {
        "course": (
            {
                "slug": "dsm-franca",
                "title": "DSM Fatec Franca",
                "summary": "Resumo do curso",
                "graduate_profile": "Perfil do egresso",
                "duration_semesters": 6,
                "shifts": ["Noturno"],
                "admission_forms": ["Vestibular"],
            },
            {
                "slug": "dsm-franca",
                "title": "DSM Fatec Franca Atualizado",
                "summary": "Resumo atualizado",
                "graduate_profile": "Perfil atualizado",
                "duration_semesters": 6,
                "shifts": ["Noturno", "Matutino"],
                "admission_forms": ["Vestibular", "Provão Paulista"],
            },
        ),
        "curriculum": (
            {
                "code": "DSM101",
                "name": "Algoritmos",
                "semester": 1,
                "workload_hours": 80,
                "description": "Lógica de programação",
            },
            {
                "code": "DSM101",
                "name": "Algoritmos e Estruturas",
                "semester": 1,
                "workload_hours": 80,
                "description": "Ementa revisada",
            },
        ),
        "projects": (
            {
                "title": "DSM Conecta",
                "summary": "Plataforma do curso",
                "description": "Descrição completa",
                "image_url": "https://cdn.example.com/p.png",
                "technologies": ["Python", "Flutter"],
                "semester_label": "4º Semestre",
                "authors": ["Equipe DSM"],
                "repository_url": "https://github.com/CaioMtho/dsm-conecta",
            },
            {
                "title": "DSM Conecta v2",
                "summary": "Plataforma atualizada",
                "description": "Descrição v2",
                "image_url": "https://cdn.example.com/p2.png",
                "technologies": ["Python", "FastAPI", "Flutter"],
                "semester_label": "4º Semestre",
                "authors": ["Equipe DSM"],
                "repository_url": "https://github.com/CaioMtho/dsm-conecta",
            },
        ),
        "testimonials": (
            {
                "author_name": "Maria Souza",
                "author_role": "egresso",
                "graduation_year": 2025,
                "quote": "Excelente formação prática.",
                "photo_url": None,
            },
            {
                "author_name": "Maria Souza",
                "author_role": "egresso",
                "graduation_year": 2025,
                "quote": "Excelente formação prática e atualizada.",
                "photo_url": "https://cdn.example.com/maria.jpg",
            },
        ),
        "events": (
            {
                "title": "Feira Tecnológica",
                "description": "Mostra de projetos",
                "event_type": "feira",
                "location_name": "Campus Fatec",
                "latitude": -20.5386,
                "longitude": -47.4008,
                "starts_at": starts,
                "ends_at": ends,
            },
            {
                "title": "Feira Tecnológica Atualizada",
                "description": "Mostra anual de projetos",
                "event_type": "feira",
                "location_name": "Auditório Fatec",
                "latitude": -20.5386,
                "longitude": -47.4008,
                "starts_at": starts,
                "ends_at": ends,
            },
        ),
        "faqs": (
            {
                "question": "O curso é gratuito?",
                "answer": "Sim, totalmente gratuito.",
                "display_order": 1,
            },
            {
                "question": "O curso DSM é gratuito?",
                "answer": "Sim, instituição pública estadual.",
                "display_order": 1,
            },
        ),
        "quiz/questions": (
            {
                "prompt": "Qual área mais atrai você?",
                "display_order": 1,
                "options": [
                    {
                        "label": "Apps Mobile e Web",
                        "display_order": 1,
                        "weight_frontend_mobile": 3,
                        "weight_backend_dados": 0,
                        "weight_infra_iot": 0,
                        "weight_fullstack": 1,
                    },
                    {
                        "label": "APIs e Dados",
                        "display_order": 2,
                        "weight_frontend_mobile": 0,
                        "weight_backend_dados": 3,
                        "weight_infra_iot": 0,
                        "weight_fullstack": 1,
                    },
                ],
            },
            {
                "prompt": "Qual área mais atrai você hoje?",
                "display_order": 1,
                "options": [
                    {
                        "label": "Interfaces e UX",
                        "display_order": 1,
                        "weight_frontend_mobile": 3,
                        "weight_backend_dados": 0,
                        "weight_infra_iot": 0,
                        "weight_fullstack": 1,
                    },
                    {
                        "label": "Servidores e IoT",
                        "display_order": 2,
                        "weight_frontend_mobile": 0,
                        "weight_backend_dados": 1,
                        "weight_infra_iot": 3,
                        "weight_fullstack": 0,
                    },
                ],
            },
        ),
    }


@pytest.mark.parametrize(
    "resource",
    [
        "course",
        "curriculum",
        "projects",
        "testimonials",
        "events",
        "faqs",
        "quiz/questions",
    ],
)
async def test_admin_rn07_full_lifecycle_matrix_for_every_resource(
    resource: str,
    content_client: AsyncClient,
    test_settings: GatewaySettings,
):
    coord_headers, editor_headers, coord_id = await _auth_headers_pair(
        content_client, test_settings
    )
    create_body, update_body = _sample_payloads()[resource]
    base_url = f"/api/v1/admin/{resource}"

    unauth = await content_client.get(base_url)
    assert unauth.status_code == 401
    assert unauth.json()["error"]["code"] == "token_missing"

    for forbidden_status in ("publicado", "arquivado"):
        bad_create = await content_client.post(
            base_url,
            headers=editor_headers,
            json={**create_body, "status": forbidden_status},
        )
        assert bad_create.status_code == 403
        assert bad_create.json()["error"]["code"] == "insufficient_permissions"

    draft_resp = await content_client.post(
        base_url,
        headers=editor_headers,
        json={**create_body, "status": "rascunho"},
    )
    assert draft_resp.status_code == 201, draft_resp.text
    draft = draft_resp.json()
    item_id = draft["id"]
    assert draft["status"] == "rascunho"
    assert draft["approved_by"] is None
    assert draft["approved_at"] is None

    get_one = await content_client.get(f"{base_url}/{item_id}", headers=editor_headers)
    assert get_one.status_code == 200
    assert get_one.json()["id"] == item_id

    for forbidden_target in ("rascunho", "publicado", "arquivado"):
        bad_patch = await content_client.patch(
            f"{base_url}/{item_id}/status",
            headers=editor_headers,
            json={"status": forbidden_target},
        )
        assert bad_patch.status_code == 403
        assert bad_patch.json()["error"]["code"] == "insufficient_permissions"

    to_pending = await content_client.patch(
        f"{base_url}/{item_id}/status",
        headers=editor_headers,
        json={"status": "pendente_aprovacao"},
    )
    assert to_pending.status_code == 200
    assert to_pending.json()["status"] == "pendente_aprovacao"

    editor_publish = await content_client.patch(
        f"{base_url}/{item_id}/status",
        headers=editor_headers,
        json={"status": "publicado"},
    )
    assert editor_publish.status_code == 403
    assert editor_publish.json()["error"]["code"] == "insufficient_permissions"

    approved = await content_client.patch(
        f"{base_url}/{item_id}/status",
        headers=coord_headers,
        json={"status": "publicado"},
    )
    assert approved.status_code == 200
    approved_data = approved.json()
    assert approved_data["status"] == "publicado"
    assert approved_data["approved_by"] == coord_id
    assert approved_data["approved_at"] is not None

    coord_put = await content_client.put(
        f"{base_url}/{item_id}",
        headers=coord_headers,
        json=update_body,
    )
    assert coord_put.status_code == 200
    assert coord_put.json()["status"] == "publicado"
    assert coord_put.json()["approved_by"] == coord_id
    assert coord_put.json()["approved_at"] == approved_data["approved_at"]

    editor_put = await content_client.put(
        f"{base_url}/{item_id}",
        headers=editor_headers,
        json=create_body,
    )
    assert editor_put.status_code == 200
    assert editor_put.json()["status"] == "pendente_aprovacao"
    assert editor_put.json()["approved_by"] is None
    assert editor_put.json()["approved_at"] is None

    list_filtered = await content_client.get(
        f"{base_url}?status=pendente_aprovacao&limit=10&offset=0",
        headers=editor_headers,
    )
    assert list_filtered.status_code == 200
    assert list_filtered.json()["total"] == 1
    assert list_filtered.json()["items"][0]["id"] == item_id

    editor_delete = await content_client.delete(
        f"{base_url}/{item_id}", headers=editor_headers
    )
    assert editor_delete.status_code == 403
    assert editor_delete.json()["error"]["code"] == "insufficient_permissions"

    coord_delete = await content_client.delete(
        f"{base_url}/{item_id}", headers=coord_headers
    )
    assert coord_delete.status_code == 204

    missing = await content_client.get(f"{base_url}/{item_id}", headers=coord_headers)
    assert missing.status_code == 404
    assert missing.json()["error"]["code"] == "resource_not_found"


async def test_public_endpoints_expose_only_published_and_hide_sensitive_fields(
    content_client: AsyncClient,
    test_settings: GatewaySettings,
):
    coord_headers, editor_headers, _ = await _auth_headers_pair(
        content_client, test_settings
    )

    assert (await content_client.get("/api/v1/course")).status_code == 404

    for st, slug in (
        ("rascunho", "dsm-draft"),
        ("pendente_aprovacao", "dsm-pending"),
        ("arquivado", "dsm-archived"),
    ):
        resp = await content_client.post(
            "/api/v1/admin/course",
            headers=coord_headers,
            json={
                "slug": slug,
                "title": slug,
                "summary": "S",
                "graduate_profile": "P",
                "duration_semesters": 6,
                "shifts": ["Noturno"],
                "admission_forms": ["Vestibular"],
                "status": st,
            },
        )
        assert resp.status_code == 201
    assert (await content_client.get("/api/v1/course")).status_code == 404

    pub_course = await content_client.post(
        "/api/v1/admin/course",
        headers=coord_headers,
        json={
            "slug": "dsm-pub",
            "title": "DSM Publicado",
            "summary": "S",
            "graduate_profile": "P",
            "duration_semesters": 6,
            "shifts": ["Noturno"],
            "admission_forms": ["Vestibular"],
            "status": "publicado",
        },
    )
    assert pub_course.status_code == 201
    course_resp = await content_client.get("/api/v1/course")
    assert course_resp.status_code == 200
    assert course_resp.json()["slug"] == "dsm-pub"

    for code, sem, st in (
        ("DSM201", 2, "publicado"),
        ("DSM102", 1, "publicado"),
        ("DSM101", 1, "publicado"),
        ("DSM103", 1, "rascunho"),
        ("DSM104", 1, "pendente_aprovacao"),
        ("DSM105", 1, "arquivado"),
    ):
        await content_client.post(
            "/api/v1/admin/curriculum",
            headers=coord_headers,
            json={
                "code": code,
                "name": f"Disciplina {code}",
                "semester": sem,
                "workload_hours": 80,
                "description": "Desc",
                "status": st,
            },
        )
    curr_all = await content_client.get("/api/v1/curriculum")
    assert curr_all.status_code == 200
    assert [i["code"] for i in curr_all.json()["items"]] == [
        "DSM101",
        "DSM102",
        "DSM201",
    ]
    curr_s1 = await content_client.get("/api/v1/curriculum?semester=1&limit=1&offset=1")
    assert curr_s1.status_code == 200
    assert curr_s1.json()["total"] == 2
    assert [i["code"] for i in curr_s1.json()["items"]] == ["DSM102"]

    p_pub = (
        await content_client.post(
            "/api/v1/admin/projects",
            headers=coord_headers,
            json={
                "title": "Projeto Python",
                "summary": "S",
                "description": "D",
                "technologies": ["Python", "FastAPI"],
                "semester_label": "4º Sem",
                "authors": ["A"],
                "status": "publicado",
            },
        )
    ).json()
    p_draft = (
        await content_client.post(
            "/api/v1/admin/projects",
            headers=coord_headers,
            json={
                "title": "Projeto Draft",
                "summary": "S",
                "description": "D",
                "technologies": ["Python"],
                "semester_label": "4º Sem",
                "authors": ["A"],
                "status": "rascunho",
            },
        )
    ).json()

    projs = await content_client.get("/api/v1/projects?technology=PYTHON")
    assert projs.status_code == 200
    assert projs.json()["total"] == 1
    assert projs.json()["items"][0]["id"] == p_pub["id"]
    projs_padded = await content_client.get("/api/v1/projects?technology=%20Python%20")
    assert projs_padded.status_code == 200
    assert projs_padded.json()["total"] == 1
    assert projs_padded.json()["items"][0]["id"] == p_pub["id"]
    projs_blank = await content_client.get("/api/v1/projects?technology=%20%20%20")
    assert projs_blank.status_code == 422
    assert (await content_client.get(f"/api/v1/projects/{p_pub['id']}")).status_code == 200
    assert (
        await content_client.get(f"/api/v1/projects/{p_draft['id']}")
    ).status_code == 404

    await content_client.post(
        "/api/v1/admin/testimonials",
        headers=coord_headers,
        json={
            "author_name": "Egresso Pub",
            "author_role": "egresso",
            "graduation_year": 2024,
            "quote": "Ótimo",
            "status": "publicado",
        },
    )
    await content_client.post(
        "/api/v1/admin/testimonials",
        headers=coord_headers,
        json={
            "author_name": "Estudante Pub",
            "author_role": "estudante",
            "quote": "Legal",
            "status": "publicado",
        },
    )
    await content_client.post(
        "/api/v1/admin/testimonials",
        headers=coord_headers,
        json={
            "author_name": "Egresso Draft",
            "author_role": "egresso",
            "quote": "Oculto",
            "status": "pendente_aprovacao",
        },
    )
    testi = await content_client.get("/api/v1/testimonials?author_role=egresso")
    assert testi.status_code == 200
    assert testi.json()["total"] == 1
    assert testi.json()["items"][0]["author_name"] == "Egresso Pub"

    now = datetime.now(UTC)
    ev_future = (
        await content_client.post(
            "/api/v1/admin/events",
            headers=coord_headers,
            json={
                "title": "Feira Futura",
                "description": "D",
                "event_type": "feira",
                "location_name": "Campus",
                "starts_at": (now + timedelta(days=5)).isoformat(),
                "ends_at": (now + timedelta(days=5, hours=4)).isoformat(),
                "status": "publicado",
            },
        )
    ).json()
    assert ev_future["qr_token"]

    await content_client.post(
        "/api/v1/admin/events",
        headers=coord_headers,
        json={
            "title": "Palestra Passada",
            "description": "D",
            "event_type": "palestra",
            "location_name": "Campus",
            "starts_at": (now - timedelta(days=5)).isoformat(),
            "ends_at": (now - timedelta(days=4)).isoformat(),
            "status": "publicado",
        },
    )
    ev_draft = (
        await content_client.post(
            "/api/v1/admin/events",
            headers=coord_headers,
            json={
                "title": "Evento Draft",
                "description": "D",
                "event_type": "feira",
                "location_name": "Campus",
                "starts_at": (now + timedelta(days=2)).isoformat(),
                "ends_at": (now + timedelta(days=3)).isoformat(),
                "status": "arquivado",
            },
        )
    ).json()

    upcoming_evs = await content_client.get(
        "/api/v1/events?upcoming=true&event_type=feira"
    )
    assert upcoming_evs.status_code == 200
    assert upcoming_evs.json()["total"] == 1
    pub_ev_item = upcoming_evs.json()["items"][0]
    assert pub_ev_item["id"] == ev_future["id"]
    assert "qr_token" not in pub_ev_item

    ev_detail = await content_client.get(f"/api/v1/events/{ev_future['id']}")
    assert ev_detail.status_code == 200
    assert "qr_token" not in ev_detail.json()
    assert (
        await content_client.get(f"/api/v1/events/{ev_draft['id']}")
    ).status_code == 404

    demoted = await content_client.put(
        f"/api/v1/admin/events/{ev_future['id']}",
        headers=editor_headers,
        json={
            "title": "Feira Editada pelo Editor",
            "description": "D",
            "event_type": "feira",
            "location_name": "Campus",
            "starts_at": (now + timedelta(days=5)).isoformat(),
            "ends_at": (now + timedelta(days=5, hours=4)).isoformat(),
        },
    )
    assert demoted.status_code == 200
    assert demoted.json()["status"] == "pendente_aprovacao"
    assert (
        await content_client.get(f"/api/v1/events/{ev_future['id']}")
    ).status_code == 404

    for order, q, st in (
        (2, "Segunda?", "publicado"),
        (1, "Primeira?", "publicado"),
        (0, "Rascunho?", "rascunho"),
    ):
        await content_client.post(
            "/api/v1/admin/faqs",
            headers=coord_headers,
            json={"question": q, "answer": "Resp", "display_order": order, "status": st},
        )
    faqs_resp = await content_client.get("/api/v1/faqs")
    assert faqs_resp.status_code == 200
    assert [f["question"] for f in faqs_resp.json()["items"]] == [
        "Primeira?",
        "Segunda?",
    ]

    await content_client.post(
        "/api/v1/admin/quiz/questions",
        headers=coord_headers,
        json={
            "prompt": "Questão 2",
            "display_order": 2,
            "status": "publicado",
            "options": [
                {"label": "Op B", "display_order": 2, "weight_fullstack": 2},
                {"label": "Op A", "display_order": 1, "weight_infra_iot": 3},
            ],
        },
    )
    await content_client.post(
        "/api/v1/admin/quiz/questions",
        headers=coord_headers,
        json={
            "prompt": "Questão 1",
            "display_order": 1,
            "status": "publicado",
            "options": [
                {"label": "Front", "display_order": 1, "weight_frontend_mobile": 3},
                {"label": "Back", "display_order": 2, "weight_backend_dados": 3},
            ],
        },
    )
    await content_client.post(
        "/api/v1/admin/quiz/questions",
        headers=coord_headers,
        json={
            "prompt": "Questão Oculta",
            "display_order": 0,
            "status": "pendente_aprovacao",
            "options": [
                {"label": "X", "display_order": 1, "weight_frontend_mobile": 1},
                {"label": "Y", "display_order": 2, "weight_backend_dados": 1},
            ],
        },
    )
    quiz_resp = await content_client.get("/api/v1/quiz/questions")
    assert quiz_resp.status_code == 200
    questions = quiz_resp.json()
    assert [q["prompt"] for q in questions] == ["Questão 1", "Questão 2"]
    assert [o["label"] for o in questions[1]["options"]] == ["Op A", "Op B"]
    for q in questions:
        for opt in q["options"]:
            assert set(opt.keys()) == {"id", "label", "display_order"}
            assert not any(k.startswith("weight_") for k in opt)


async def test_validation_errors_for_events_and_quiz(
    content_client: AsyncClient, test_settings: GatewaySettings
):
    coord_headers, _, _ = await _auth_headers_pair(content_client, test_settings)
    now = datetime.now(UTC)

    bad_event = await content_client.post(
        "/api/v1/admin/events",
        headers=coord_headers,
        json={
            "title": "Inválido",
            "description": "D",
            "event_type": "palestra",
            "location_name": "Campus",
            "starts_at": now.isoformat(),
            "ends_at": now.isoformat(),
        },
    )
    assert bad_event.status_code == 422
    assert bad_event.json()["error"]["code"] == "validation_error"

    one_option_quiz = await content_client.post(
        "/api/v1/admin/quiz/questions",
        headers=coord_headers,
        json={
            "prompt": "Incompleta",
            "display_order": 1,
            "options": [{"label": "Única", "display_order": 1, "weight_fullstack": 2}],
        },
    )
    assert one_option_quiz.status_code == 422

    zero_weight_quiz = await content_client.post(
        "/api/v1/admin/quiz/questions",
        headers=coord_headers,
        json={
            "prompt": "Pesos zerados",
            "display_order": 1,
            "options": [
                {"label": "A", "display_order": 1, "weight_fullstack": 2},
                {
                    "label": "B",
                    "display_order": 2,
                    "weight_frontend_mobile": 0,
                    "weight_backend_dados": 0,
                    "weight_infra_iot": 0,
                    "weight_fullstack": 0,
                },
            ],
        },
    )
    assert zero_weight_quiz.status_code == 422


async def test_admin_contact_messages_list_filter_and_resolve(
    content_client: AsyncClient,
    content_repo: InMemoryContentRepository,
    test_settings: GatewaySettings,
):
    coord_headers, editor_headers, _ = await _auth_headers_pair(
        content_client, test_settings
    )
    m1 = content_repo.seed_contact_message(
        subject="Dúvida 1", message="Como funciona o vestibular?", is_resolved=False
    )
    content_repo.seed_contact_message(
        subject="Dúvida 2", message="Já resolvida", is_resolved=True
    )

    unresolved = await content_client.get(
        "/api/v1/admin/contact-messages?is_resolved=false",
        headers=editor_headers,
    )
    assert unresolved.status_code == 200
    assert unresolved.json()["total"] == 1
    assert unresolved.json()["items"][0]["id"] == str(m1.id)

    resolved_resp = await content_client.patch(
        f"/api/v1/admin/contact-messages/{m1.id}/resolve",
        headers=editor_headers,
        json={"is_resolved": True},
    )
    assert resolved_resp.status_code == 200
    data = resolved_resp.json()
    assert data["is_resolved"] is True
    assert data["resolved_by"] is not None
    assert data["resolved_at"] is not None

    all_resolved = await content_client.get(
        "/api/v1/admin/contact-messages?is_resolved=true",
        headers=coord_headers,
    )
    assert all_resolved.status_code == 200
    assert all_resolved.json()["total"] == 2

    missing = await content_client.patch(
        f"/api/v1/admin/contact-messages/{uuid4()}/resolve",
        headers=coord_headers,
        json={"is_resolved": True},
    )
    assert missing.status_code == 404


async def test_https_enforced_only_on_admin_content_and_openapi_complete(
    users_repo, fake_pool
):
    https_settings = GatewaySettings(
        jwt_secret="https-test-secret-key-with-more-than-32-bytes",
        admin_initial_password="HardenedPassword@2026",
        require_https_admin=True,
    )
    https_auth = AuthService(users_repo=users_repo, settings=https_settings)
    await https_auth.ensure_initial_admin()
    repo = InMemoryContentRepository()
    svc = ContentService(repo=repo)

    app = create_app(settings=https_settings, init_db=False)
    app.state.db_pool = fake_pool
    app.dependency_overrides[get_auth_service] = lambda: https_auth
    app.dependency_overrides[get_content_service] = lambda: svc

    transport = ASGITransport(app=app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        assert (await ac.get("/api/v1/faqs")).status_code == 200
        blocked = await ac.get("/api/v1/admin/faqs")
        assert blocked.status_code == 403
        assert blocked.json()["error"]["code"] == "https_required"

        spec = (await ac.get("/openapi.json")).json()
        assert "HTTPValidationError" not in spec["components"]["schemas"]

        expected_public_paths = [
            "/api/v1/course",
            "/api/v1/curriculum",
            "/api/v1/projects",
            "/api/v1/projects/{project_id}",
            "/api/v1/testimonials",
            "/api/v1/events",
            "/api/v1/events/{event_id}",
            "/api/v1/faqs",
            "/api/v1/quiz/questions",
        ]
        for path in expected_public_paths:
            assert path in spec["paths"], f"Rota pública ausente no OpenAPI: {path}"
            get_op = spec["paths"][path]["get"]
            assert "Public Content" in get_op["tags"]
            assert "security" not in get_op

        expected_admin_resources = [
            "course",
            "curriculum",
            "projects",
            "testimonials",
            "events",
            "faqs",
            "quiz/questions",
        ]
        for res in expected_admin_resources:
            col = f"/api/v1/admin/{res}"
            assert col in spec["paths"], f"Rota admin ausente no OpenAPI: {col}"
            assert {"HTTPBearer": []} in spec["paths"][col]["get"]["security"]
            assert {"HTTPBearer": []} in spec["paths"][col]["post"]["security"]
            assert "Admin Content" in spec["paths"][col]["get"]["tags"]

        assert "/api/v1/admin/contact-messages" in spec["paths"]
        assert "/api/v1/admin/contact-messages/{message_id}/resolve" in spec["paths"]
