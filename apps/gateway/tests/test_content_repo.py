from __future__ import annotations

import json
from contextlib import asynccontextmanager
from datetime import UTC, datetime, timedelta
from uuid import uuid4

import asyncpg
import pytest
from gateway.errors import AppError
from gateway.repositories.content_repo import ContentRepository, _parse_json_str_list
from gateway.schemas.content import QuizOptionInput


class StubConnection:
    def __init__(self, pool: StubPool) -> None:
        self._pool = pool

    @asynccontextmanager
    async def transaction(self):
        self._pool.transactions += 1
        yield

    async def fetchrow(self, query: str, *args):
        return await self._pool.fetchrow(query, *args)

    async def fetch(self, query: str, *args):
        return await self._pool.fetch(query, *args)

    async def execute(self, query: str, *args):
        return await self._pool.execute(query, *args)


class StubPool:
    def __init__(self) -> None:
        self.fetchrow_results: list = []
        self.fetch_results: list = []
        self.fetchval_results: list = []
        self.calls: list[tuple[str, str, tuple]] = []
        self.raise_on_fetchrow: Exception | None = None
        self.transactions = 0

    @asynccontextmanager
    async def acquire(self):
        yield StubConnection(self)

    async def fetchrow(self, query: str, *args):
        self.calls.append(("fetchrow", query, args))
        if self.raise_on_fetchrow is not None:
            exc = self.raise_on_fetchrow
            self.raise_on_fetchrow = None
            raise exc
        return self.fetchrow_results.pop(0) if self.fetchrow_results else None

    async def fetch(self, query: str, *args):
        self.calls.append(("fetch", query, args))
        return self.fetch_results.pop(0) if self.fetch_results else []

    async def fetchval(self, query: str, *args):
        self.calls.append(("fetchval", query, args))
        return self.fetchval_results.pop(0) if self.fetchval_results else 0

    async def execute(self, query: str, *args):
        self.calls.append(("execute", query, args))
        return "OK"


def _now() -> datetime:
    return datetime.now(UTC)


def test_parse_json_str_list_handles_json_list_and_other():
    assert _parse_json_str_list('["Python", "SQL"]') == ["Python", "SQL"]
    assert _parse_json_str_list(["Flutter", "Dart"]) == ["Flutter", "Dart"]
    assert _parse_json_str_list('{"not": "list"}') == []
    assert _parse_json_str_list(None) == []


async def test_course_repository_crud_jsonb_and_conflict():
    pool = StubPool()
    repo = ContentRepository(pool)  # type: ignore[arg-type]
    now = _now()
    uid = uuid4()
    row = {
        "id": uuid4(),
        "slug": "dsm-fatec",
        "title": "DSM",
        "summary": "Resumo",
        "graduate_profile": "Perfil",
        "duration_semesters": 6,
        "shifts": json.dumps(["Noturno"]),
        "admission_forms": json.dumps(["Vestibular"]),
        "status": "publicado",
        "created_by": uid,
        "approved_by": uid,
        "approved_at": now,
        "created_at": now,
        "updated_at": now,
    }

    pool.fetchrow_results.append(row)
    latest = await repo.get_latest_published_course()
    assert latest is not None
    assert latest.shifts == ["Noturno"]

    pool.fetchval_results.append(1)
    pool.fetch_results.append([row])
    items, total = await repo.list_courses(status="publicado", limit=10, offset=0)
    assert total == 1
    assert len(items) == 1

    pool.fetchrow_results.append(row)
    assert await repo.get_course_by_id(row["id"]) is not None

    pool.fetchrow_results.append(row)
    created = await repo.create_course(
        slug="dsm-fatec",
        title="DSM",
        summary="Resumo",
        graduate_profile="Perfil",
        duration_semesters=6,
        shifts=["Noturno"],
        admission_forms=["Vestibular"],
        status="publicado",
        created_by=uid,
        approved_by=uid,
        approved_at=now,
    )
    assert created.slug == "dsm-fatec"
    assert pool.calls[-1][2][5] == json.dumps(["Noturno"])

    pool.fetchrow_results.append(row)
    updated = await repo.update_course(
        row["id"],
        slug="dsm-fatec",
        title="DSM 2",
        summary="Resumo",
        graduate_profile="Perfil",
        duration_semesters=6,
        shifts=["Noturno"],
        admission_forms=["Vestibular"],
        status="publicado",
        approved_by=uid,
        approved_at=now,
    )
    assert updated is not None

    pool.fetchrow_results.append(row)
    status_updated = await repo.update_course_status(
        row["id"], status="arquivado", approved_by=uid, approved_at=now
    )
    assert status_updated is not None

    for fn in (
        lambda: repo.create_course(
            slug="dsm-fatec",
            title="DSM",
            summary="Resumo",
            graduate_profile="Perfil",
            duration_semesters=6,
            shifts=[],
            admission_forms=[],
            status="rascunho",
            created_by=uid,
            approved_by=None,
            approved_at=None,
        ),
        lambda: repo.update_course(
            row["id"],
            slug="dsm-fatec",
            title="DSM",
            summary="Resumo",
            graduate_profile="Perfil",
            duration_semesters=6,
            shifts=[],
            admission_forms=[],
            status="rascunho",
            approved_by=None,
            approved_at=None,
        ),
    ):
        pool.raise_on_fetchrow = asyncpg.UniqueViolationError("duplicate slug")
        with pytest.raises(AppError) as exc_info:
            await fn()
        assert exc_info.value.status_code == 409

    pool.fetchrow_results.append({"id": row["id"]})
    assert await repo.delete_course(row["id"]) is True
    pool.fetchrow_results.append(None)
    assert await repo.delete_course(uuid4()) is False


async def test_curriculum_testimonials_faqs_and_contact_messages_repository():
    pool = StubPool()
    repo = ContentRepository(pool)  # type: ignore[arg-type]
    now = _now()
    uid = uuid4()

    curr_row = {
        "id": uuid4(),
        "code": "DSM101",
        "name": "Algoritmos",
        "semester": 1,
        "workload_hours": 80,
        "description": "Desc",
        "status": "publicado",
        "created_by": uid,
        "approved_by": uid,
        "approved_at": now,
        "created_at": now,
        "updated_at": now,
    }
    pool.fetchval_results.append(1)
    pool.fetch_results.append([curr_row])
    c_items, c_total = await repo.list_curriculum(status="publicado", semester=1)
    assert c_total == 1 and c_items[0].code == "DSM101"

    pool.fetchrow_results.extend([curr_row, curr_row, curr_row, curr_row, {"id": curr_row["id"]}])
    assert await repo.get_curriculum_by_id(curr_row["id"]) is not None
    assert (
        await repo.create_curriculum(
            code="DSM101",
            name="Algoritmos",
            semester=1,
            workload_hours=80,
            description="Desc",
            status="rascunho",
            created_by=uid,
            approved_by=None,
            approved_at=None,
        )
    ).code == "DSM101"
    assert (
        await repo.update_curriculum(
            curr_row["id"],
            code="DSM101",
            name="Algoritmos 2",
            semester=1,
            workload_hours=80,
            description="Desc",
            status="rascunho",
            approved_by=None,
            approved_at=None,
        )
        is not None
    )
    assert (
        await repo.update_curriculum_status(
            curr_row["id"], status="publicado", approved_by=uid, approved_at=now
        )
        is not None
    )
    assert await repo.delete_curriculum(curr_row["id"]) is True

    for call in (
        lambda: repo.create_curriculum(
            code="DSM101",
            name="Alg",
            semester=1,
            workload_hours=80,
            description="D",
            status="rascunho",
            created_by=uid,
            approved_by=None,
            approved_at=None,
        ),
        lambda: repo.update_curriculum(
            curr_row["id"],
            code="DSM101",
            name="Alg",
            semester=1,
            workload_hours=80,
            description="D",
            status="rascunho",
            approved_by=None,
            approved_at=None,
        ),
    ):
        pool.raise_on_fetchrow = asyncpg.UniqueViolationError("dup code")
        with pytest.raises(AppError) as exc_info:
            await call()
        assert exc_info.value.status_code == 409

    testi_row = {
        "id": uuid4(),
        "author_name": "Maria",
        "author_role": "egresso",
        "graduation_year": 2025,
        "quote": "Ótimo curso",
        "photo_url": None,
        "status": "publicado",
        "created_by": uid,
        "approved_by": uid,
        "approved_at": now,
        "created_at": now,
        "updated_at": now,
    }
    pool.fetchval_results.append(1)
    pool.fetch_results.append([testi_row])
    t_items, t_total = await repo.list_testimonials(
        status="publicado", author_role="egresso"
    )
    assert t_total == 1 and t_items[0].author_name == "Maria"

    pool.fetchrow_results.extend(
        [testi_row, testi_row, testi_row, testi_row, {"id": testi_row["id"]}]
    )
    assert await repo.get_testimonial_by_id(testi_row["id"]) is not None
    assert (
        await repo.create_testimonial(
            author_name="Maria",
            author_role="egresso",
            graduation_year=2025,
            quote="Ótimo",
            photo_url=None,
            status="rascunho",
            created_by=uid,
            approved_by=None,
            approved_at=None,
        )
    ).id == testi_row["id"]
    assert (
        await repo.update_testimonial(
            testi_row["id"],
            author_name="Maria",
            author_role="egresso",
            graduation_year=2025,
            quote="Atualizado",
            photo_url=None,
            status="rascunho",
            approved_by=None,
            approved_at=None,
        )
        is not None
    )
    assert (
        await repo.update_testimonial_status(
            testi_row["id"], status="publicado", approved_by=uid, approved_at=now
        )
        is not None
    )
    assert await repo.delete_testimonial(testi_row["id"]) is True

    faq_row = {
        "id": uuid4(),
        "question": "P?",
        "answer": "R.",
        "display_order": 1,
        "status": "publicado",
        "created_by": uid,
        "approved_by": uid,
        "approved_at": now,
        "created_at": now,
        "updated_at": now,
    }
    pool.fetchval_results.append(1)
    pool.fetch_results.append([faq_row])
    f_items, f_total = await repo.list_faqs(status="publicado")
    assert f_total == 1 and f_items[0].question == "P?"

    pool.fetchrow_results.extend(
        [faq_row, faq_row, faq_row, faq_row, {"id": faq_row["id"]}]
    )
    assert await repo.get_faq_by_id(faq_row["id"]) is not None
    assert (
        await repo.create_faq(
            question="P?",
            answer="R.",
            display_order=1,
            status="rascunho",
            created_by=uid,
            approved_by=None,
            approved_at=None,
        )
    ).id == faq_row["id"]
    assert (
        await repo.update_faq(
            faq_row["id"],
            question="P2?",
            answer="R2.",
            display_order=2,
            status="rascunho",
            approved_by=None,
            approved_at=None,
        )
        is not None
    )
    assert (
        await repo.update_faq_status(
            faq_row["id"], status="publicado", approved_by=uid, approved_at=now
        )
        is not None
    )
    assert await repo.delete_faq(faq_row["id"]) is True

    msg_row = {
        "id": uuid4(),
        "session_id": uuid4(),
        "sender_name": "João",
        "sender_email": "joao@example.com",
        "subject": "Dúvida",
        "message": "Olá",
        "is_resolved": True,
        "resolved_by": uid,
        "resolved_at": now,
        "created_at": now,
    }
    pool.fetchval_results.append(1)
    pool.fetch_results.append([msg_row])
    m_items, m_total = await repo.list_contact_messages(is_resolved=True)
    assert m_total == 1 and m_items[0].subject == "Dúvida"

    pool.fetchrow_results.append(msg_row)
    resolved = await repo.resolve_contact_message(
        msg_row["id"], is_resolved=True, resolved_by=uid, resolved_at=now
    )
    assert resolved is not None and resolved.is_resolved is True


async def test_projects_and_events_repository_crud_filters_and_conflicts():
    pool = StubPool()
    repo = ContentRepository(pool)  # type: ignore[arg-type]
    now = _now()
    uid = uuid4()
    proj_row = {
        "id": uuid4(),
        "title": "DSM Conecta",
        "summary": "Resumo",
        "description": "Desc",
        "image_url": None,
        "technologies": '["Python", "Flutter"]',
        "semester_label": "4º Sem",
        "authors": '["Equipe"]',
        "repository_url": None,
        "status": "publicado",
        "created_by": uid,
        "approved_by": uid,
        "approved_at": now,
        "created_at": now,
        "updated_at": now,
    }
    pool.fetchval_results.append(1)
    pool.fetch_results.append([proj_row])
    projects, total = await repo.list_projects(
        status="publicado", technology="python", limit=20, offset=0
    )
    assert total == 1
    assert projects[0].technologies == ["Python", "Flutter"]
    assert "jsonb_array_elements_text" in pool.calls[-1][1]

    pool.fetchrow_results.extend(
        [proj_row, proj_row, proj_row, proj_row, {"id": proj_row["id"]}]
    )
    assert await repo.get_project_by_id(proj_row["id"], only_published=True) is not None
    assert (
        await repo.create_project(
            title="DSM",
            summary="S",
            description="D",
            image_url=None,
            technologies=["Python"],
            semester_label="4º",
            authors=["A"],
            repository_url=None,
            status="rascunho",
            created_by=uid,
            approved_by=None,
            approved_at=None,
        )
    ).id == proj_row["id"]
    assert (
        await repo.update_project(
            proj_row["id"],
            title="DSM 2",
            summary="S",
            description="D",
            image_url=None,
            technologies=["Python"],
            semester_label="4º",
            authors=["A"],
            repository_url=None,
            status="rascunho",
            approved_by=None,
            approved_at=None,
        )
        is not None
    )
    assert (
        await repo.update_project_status(
            proj_row["id"], status="publicado", approved_by=uid, approved_at=now
        )
        is not None
    )
    assert await repo.delete_project(proj_row["id"]) is True

    event_row = {
        "id": uuid4(),
        "title": "Feira",
        "description": "Desc",
        "event_type": "feira",
        "location_name": "Campus",
        "latitude": -20.5,
        "longitude": -47.4,
        "starts_at": now + timedelta(hours=1),
        "ends_at": now + timedelta(hours=3),
        "qr_token": "tok-123",
        "status": "publicado",
        "created_by": uid,
        "approved_by": uid,
        "approved_at": now,
        "created_at": now,
        "updated_at": now,
    }
    pool.fetchval_results.append(1)
    pool.fetch_results.append([event_row])
    events, ev_total = await repo.list_events(
        status="publicado", upcoming=True, event_type="feira", limit=20, offset=0
    )
    assert ev_total == 1
    assert events[0].qr_token == "tok-123"
    assert "ends_at >= now()" in pool.calls[-1][1]

    pool.fetchrow_results.extend(
        [event_row, event_row, event_row, event_row, {"id": event_row["id"]}]
    )
    assert await repo.get_event_by_id(event_row["id"], only_published=True) is not None
    assert (
        await repo.create_event(
            title="Feira",
            description="D",
            event_type="feira",
            location_name="Campus",
            latitude=None,
            longitude=None,
            starts_at=now,
            ends_at=now + timedelta(hours=1),
            qr_token="tok-123",
            status="rascunho",
            created_by=uid,
            approved_by=None,
            approved_at=None,
        )
    ).qr_token == "tok-123"
    assert (
        await repo.update_event(
            event_row["id"],
            title="Feira 2",
            description="D",
            event_type="feira",
            location_name="Campus",
            latitude=None,
            longitude=None,
            starts_at=now,
            ends_at=now + timedelta(hours=2),
            qr_token="tok-123",
            status="rascunho",
            approved_by=None,
            approved_at=None,
        )
        is not None
    )
    assert (
        await repo.update_event_status(
            event_row["id"], status="publicado", approved_by=uid, approved_at=now
        )
        is not None
    )
    assert await repo.delete_event(event_row["id"]) is True

    for call in (
        lambda: repo.create_event(
            title="Feira",
            description="Desc",
            event_type="feira",
            location_name="Campus",
            latitude=None,
            longitude=None,
            starts_at=now,
            ends_at=now + timedelta(hours=1),
            qr_token="tok-123",
            status="rascunho",
            created_by=None,
            approved_by=None,
            approved_at=None,
        ),
        lambda: repo.update_event(
            event_row["id"],
            title="Feira",
            description="Desc",
            event_type="feira",
            location_name="Campus",
            latitude=None,
            longitude=None,
            starts_at=now,
            ends_at=now + timedelta(hours=1),
            qr_token="tok-123",
            status="rascunho",
            approved_by=None,
            approved_at=None,
        ),
    ):
        pool.raise_on_fetchrow = asyncpg.UniqueViolationError("duplicate qr_token")
        with pytest.raises(AppError) as exc_info:
            await call()
        assert exc_info.value.status_code == 409


async def test_quiz_repository_crud_and_transactional_create_update():
    pool = StubPool()
    repo = ContentRepository(pool)  # type: ignore[arg-type]
    now = _now()
    qid = uuid4()
    opt1_id = uuid4()
    opt2_id = uuid4()

    q_row = {
        "id": qid,
        "prompt": "Qual área você prefere?",
        "display_order": 1,
        "status": "pendente_aprovacao",
        "created_by": None,
        "approved_by": None,
        "approved_at": None,
        "created_at": now,
        "updated_at": now,
    }
    opt1_row = {
        "id": opt1_id,
        "question_id": qid,
        "label": "Frontend",
        "display_order": 1,
        "weight_frontend_mobile": 3,
        "weight_backend_dados": 0,
        "weight_infra_iot": 0,
        "weight_fullstack": 1,
    }
    opt2_row = {
        "id": opt2_id,
        "question_id": qid,
        "label": "Backend",
        "display_order": 2,
        "weight_frontend_mobile": 0,
        "weight_backend_dados": 3,
        "weight_infra_iot": 0,
        "weight_fullstack": 1,
    }

    options_in = [
        QuizOptionInput(
            label="Frontend",
            display_order=1,
            weight_frontend_mobile=3,
            weight_fullstack=1,
        ),
        QuizOptionInput(
            label="Backend",
            display_order=2,
            weight_backend_dados=3,
            weight_fullstack=1,
        ),
    ]

    pool.fetchrow_results.extend([q_row, opt1_row, opt2_row])
    created = await repo.create_quiz_question(
        prompt="Qual área você prefere?",
        display_order=1,
        options=options_in,
        status="pendente_aprovacao",
        created_by=None,
        approved_by=None,
        approved_at=None,
    )
    assert created.id == qid
    assert len(created.options) == 2
    assert pool.transactions == 1

    pool.fetchrow_results.extend([q_row, opt1_row, opt2_row])
    updated = await repo.update_quiz_question(
        qid,
        prompt="Atualizada",
        display_order=2,
        options=options_in,
        status="pendente_aprovacao",
        approved_by=None,
        approved_at=None,
    )
    assert updated is not None
    assert len(updated.options) == 2
    assert pool.transactions == 2

    pool.fetchrow_results.append(None)
    assert (
        await repo.update_quiz_question(
            uuid4(),
            prompt="Missing",
            display_order=1,
            options=options_in,
            status="rascunho",
            approved_by=None,
            approved_at=None,
        )
        is None
    )

    pool.fetch_results.extend([[q_row], [opt1_row, opt2_row]])
    published = await repo.list_published_quiz_questions()
    assert len(published) == 1
    assert len(published[0].options) == 2

    pool.fetch_results.append([])
    assert await repo.list_published_quiz_questions() == []

    pool.fetchval_results.append(1)
    pool.fetch_results.extend([[q_row], [opt1_row, opt2_row]])
    q_list, q_total = await repo.list_quiz_questions(status="pendente_aprovacao")
    assert q_total == 1 and len(q_list[0].options) == 2

    pool.fetchrow_results.append(q_row)
    pool.fetch_results.append([opt1_row, opt2_row])
    found = await repo.get_quiz_question_by_id(qid)
    assert found is not None and len(found.options) == 2

    pool.fetchrow_results.append(None)
    assert await repo.get_quiz_question_by_id(uuid4()) is None

    pool.fetchrow_results.append(q_row)
    pool.fetch_results.append([opt1_row, opt2_row])
    st_updated = await repo.update_quiz_question_status(
        qid, status="publicado", approved_by=None, approved_at=now
    )
    assert st_updated is not None

    pool.fetchrow_results.append(None)
    assert (
        await repo.update_quiz_question_status(
            uuid4(), status="publicado", approved_by=None, approved_at=now
        )
        is None
    )

    pool.fetchrow_results.append({"id": qid})
    assert await repo.delete_quiz_question(qid) is True
