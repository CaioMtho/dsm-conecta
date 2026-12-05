from __future__ import annotations

from datetime import UTC, datetime, timedelta
from uuid import uuid4

import pytest
from gateway.errors import AppError
from gateway.schemas.auth import AdminUserOut
from gateway.schemas.content import (
    ContactMessageResolveRequest,
    CourseInfoCreate,
    CourseInfoUpdate,
    CurriculumSubjectCreate,
    CurriculumSubjectUpdate,
    EventCreate,
    EventUpdate,
    FaqCreate,
    FaqUpdate,
    ProjectCreate,
    ProjectUpdate,
    QuizOptionInput,
    QuizQuestionCreate,
    QuizQuestionUpdate,
    StatusUpdateRequest,
    TestimonialCreate,
    TestimonialUpdate,
)
from gateway.services.content_service import ContentService

from ._content_fakes import InMemoryContentRepository


def _user(role: str) -> AdminUserOut:
    now = datetime.now(UTC)
    return AdminUserOut(
        id=uuid4(),
        email=f"{role}@fatec.sp.gov.br",
        name=role.capitalize(),
        role=role,  # type: ignore[arg-type]
        is_active=True,
        created_at=now,
        updated_at=now,
    )


async def test_rn07_create_rules_for_editor_and_coordinator():
    repo = InMemoryContentRepository()
    service = ContentService(repo=repo)
    editor = _user("editor")
    coordinator = _user("coordenador")

    default_faq = await service.create_faq(
        FaqCreate(question="P1?", answer="R1"), current_user=editor
    )
    assert default_faq.status == "pendente_aprovacao"
    assert default_faq.created_by == editor.id
    assert default_faq.approved_by is None
    assert default_faq.approved_at is None

    draft_faq = await service.create_faq(
        FaqCreate(question="P2?", answer="R2", status="rascunho"),
        current_user=editor,
    )
    assert draft_faq.status == "rascunho"

    for forbidden_status in ("publicado", "arquivado"):
        with pytest.raises(AppError) as exc_info:
            await service.create_faq(
                FaqCreate(
                    question="Bloqueado?",
                    answer="Não",
                    status=forbidden_status,  # type: ignore[arg-type]
                ),
                current_user=editor,
            )
        assert exc_info.value.status_code == 403
        assert exc_info.value.code == "insufficient_permissions"

    pub_faq = await service.create_faq(
        FaqCreate(question="Publicada?", answer="Sim", status="publicado"),
        current_user=coordinator,
    )
    assert pub_faq.status == "publicado"
    assert pub_faq.approved_by == coordinator.id
    assert pub_faq.approved_at is not None


async def test_rn07_update_demotes_published_for_editor_and_preserves_for_coordinator():
    repo = InMemoryContentRepository()
    service = ContentService(repo=repo)
    editor = _user("editor")
    coordinator = _user("coordenador")

    pub = await service.create_faq(
        FaqCreate(question="Inicial", answer="Resp", status="publicado"),
        current_user=coordinator,
    )
    original_approved_at = pub.approved_at

    coord_updated = await service.update_faq(
        pub.id,
        FaqUpdate(question="Editada coord", answer="Resp 2", display_order=1),
        current_user=coordinator,
    )
    assert coord_updated.status == "publicado"
    assert coord_updated.approved_by == coordinator.id
    assert coord_updated.approved_at == original_approved_at

    editor_updated = await service.update_faq(
        pub.id,
        FaqUpdate(question="Editada editor", answer="Resp 3", display_order=2),
        current_user=editor,
    )
    assert editor_updated.status == "pendente_aprovacao"
    assert editor_updated.approved_by is None
    assert editor_updated.approved_at is None


async def test_rn07_status_transitions_and_delete_permissions():
    repo = InMemoryContentRepository()
    service = ContentService(repo=repo)
    editor = _user("editor")
    coordinator = _user("coordenador")

    draft = await service.create_faq(
        FaqCreate(question="Draft", answer="A", status="rascunho"),
        current_user=editor,
    )

    for target in ("rascunho", "publicado", "arquivado"):
        with pytest.raises(AppError) as exc_info:
            await service.update_faq_status(
                draft.id,
                StatusUpdateRequest(status=target),  # type: ignore[arg-type]
                current_user=editor,
            )
        assert exc_info.value.status_code == 403
        assert exc_info.value.code == "insufficient_permissions"

    pending = await service.update_faq_status(
        draft.id,
        StatusUpdateRequest(status="pendente_aprovacao"),
        current_user=editor,
    )
    assert pending.status == "pendente_aprovacao"

    for target in ("rascunho", "pendente_aprovacao", "publicado", "arquivado"):
        with pytest.raises(AppError) as exc_info:
            await service.update_faq_status(
                pending.id,
                StatusUpdateRequest(status=target),  # type: ignore[arg-type]
                current_user=editor,
            )
        assert exc_info.value.status_code == 403
        assert exc_info.value.code == "insufficient_permissions"

    published = await service.update_faq_status(
        pending.id,
        StatusUpdateRequest(status="publicado"),
        current_user=coordinator,
    )
    assert published.status == "publicado"
    assert published.approved_by == coordinator.id
    assert published.approved_at is not None

    archived = await service.update_faq_status(
        published.id,
        StatusUpdateRequest(status="arquivado"),
        current_user=coordinator,
    )
    assert archived.status == "arquivado"

    with pytest.raises(AppError) as del_exc:
        await service.delete_faq(published.id, current_user=editor)
    assert del_exc.value.status_code == 403
    assert del_exc.value.code == "insufficient_permissions"

    await service.delete_faq(published.id, current_user=coordinator)
    with pytest.raises(AppError) as not_found:
        await service.get_admin_faq(published.id)
    assert not_found.value.status_code == 404


async def test_event_qr_token_generation_and_contact_message_resolution():
    repo = InMemoryContentRepository()
    service = ContentService(repo=repo)
    coordinator = _user("coordenador")
    editor = _user("editor")

    starts = datetime.now(UTC) + timedelta(days=1)
    created = await service.create_event(
        EventCreate(
            title="Palestra",
            description="Descrição",
            event_type="palestra",
            location_name="Auditório",
            starts_at=starts,
            ends_at=starts + timedelta(hours=2),
            status="publicado",
        ),
        current_user=coordinator,
    )
    assert created.qr_token
    assert len(created.qr_token) >= 24

    updated = await service.update_event(
        created.id,
        EventUpdate(
            title="Palestra 2",
            description="Descrição",
            event_type="palestra",
            location_name="Auditório",
            starts_at=starts,
            ends_at=starts + timedelta(hours=3),
        ),
        current_user=coordinator,
    )
    assert updated.qr_token == created.qr_token

    msg = repo.seed_contact_message(subject="Dúvida", message="Qual o horário?")
    resolved = await service.resolve_contact_message(
        msg.id,
        ContactMessageResolveRequest(is_resolved=True),
        current_user=editor,
    )
    assert resolved.is_resolved is True
    assert resolved.resolved_by == editor.id
    assert resolved.resolved_at is not None

    reopened = await service.resolve_contact_message(
        msg.id,
        ContactMessageResolveRequest(is_resolved=False),
        current_user=coordinator,
    )
    assert reopened.is_resolved is False
    assert reopened.resolved_by is None
    assert reopened.resolved_at is None


async def test_coordinator_create_archived_and_status_regression_clears_approval():
    repo = InMemoryContentRepository()
    service = ContentService(repo=repo)
    coordinator = _user("coordenador")

    archived_created = await service.create_faq(
        FaqCreate(question="Arquivada?", answer="Sim", status="arquivado"),
        current_user=coordinator,
    )
    assert archived_created.status == "arquivado"
    assert archived_created.approved_by is None
    assert archived_created.approved_at is None

    published = await service.create_faq(
        FaqCreate(question="Publicada?", answer="Sim", status="publicado"),
        current_user=coordinator,
    )
    assert published.approved_by == coordinator.id
    assert published.approved_at is not None

    for target in ("rascunho", "pendente_aprovacao"):
        reverted = await service.update_faq_status(
            published.id,
            StatusUpdateRequest(status=target),  # type: ignore[arg-type]
            current_user=coordinator,
        )
        assert reverted.status == target
        assert reverted.approved_by is None
        assert reverted.approved_at is None

        published = await service.update_faq_status(
            published.id,
            StatusUpdateRequest(status="publicado"),
            current_user=coordinator,
        )
        assert published.approved_by == coordinator.id


async def test_content_service_not_found_and_concurrent_delete_raise_404(
    monkeypatch: pytest.MonkeyPatch,
):
    repo = InMemoryContentRepository()
    service = ContentService(repo=repo)
    coordinator = _user("coordenador")
    missing_id = uuid4()
    starts = datetime.now(UTC) + timedelta(days=1)

    course_update = CourseInfoUpdate(
        slug="dsm",
        title="DSM",
        summary="Resumo",
        graduate_profile="Perfil",
        duration_semesters=6,
        shifts=["Noturno"],
        admission_forms=["Vestibular"],
    )
    curriculum_update = CurriculumSubjectUpdate(
        code="DSM001",
        name="Algoritmos",
        semester=1,
        workload_hours=80,
        description="Ementa",
    )
    project_update = ProjectUpdate(
        title="Proj",
        summary="Sum",
        description="Desc",
        technologies=["Python"],
        semester_label="1º Sem",
        authors=["Ana"],
    )
    testimonial_update = TestimonialUpdate(
        author_name="Ana",
        author_role="estudante",
        quote="Muito bom.",
    )
    event_update = EventUpdate(
        title="Evento",
        description="Desc",
        event_type="palestra",
        location_name="Auditório",
        starts_at=starts,
        ends_at=starts + timedelta(hours=1),
    )
    faq_update = FaqUpdate(question="Q?", answer="A", display_order=0)
    quiz_options = [
        QuizOptionInput(
            label="Op 1",
            display_order=1,
            weight_frontend_mobile=1,
            weight_backend_dados=0,
            weight_infra_iot=0,
            weight_fullstack=0,
        ),
        QuizOptionInput(
            label="Op 2",
            display_order=2,
            weight_frontend_mobile=0,
            weight_backend_dados=1,
            weight_infra_iot=0,
            weight_fullstack=0,
        ),
    ]
    quiz_update = QuizQuestionUpdate(
        prompt="Pergunta?", display_order=1, options=quiz_options
    )
    status_req = StatusUpdateRequest(status="publicado")

    missing_calls = [
        service.get_admin_course(missing_id),
        service.update_course(missing_id, course_update, current_user=coordinator),
        service.update_course_status(missing_id, status_req, current_user=coordinator),
        service.delete_course(missing_id, current_user=coordinator),
        service.get_admin_curriculum(missing_id),
        service.update_curriculum(missing_id, curriculum_update, current_user=coordinator),
        service.update_curriculum_status(missing_id, status_req, current_user=coordinator),
        service.delete_curriculum(missing_id, current_user=coordinator),
        service.get_admin_project(missing_id),
        service.update_project(missing_id, project_update, current_user=coordinator),
        service.update_project_status(missing_id, status_req, current_user=coordinator),
        service.delete_project(missing_id, current_user=coordinator),
        service.get_admin_testimonial(missing_id),
        service.update_testimonial(missing_id, testimonial_update, current_user=coordinator),
        service.update_testimonial_status(missing_id, status_req, current_user=coordinator),
        service.delete_testimonial(missing_id, current_user=coordinator),
        service.get_admin_event(missing_id),
        service.update_event(missing_id, event_update, current_user=coordinator),
        service.update_event_status(missing_id, status_req, current_user=coordinator),
        service.delete_event(missing_id, current_user=coordinator),
        service.get_admin_faq(missing_id),
        service.update_faq(missing_id, faq_update, current_user=coordinator),
        service.update_faq_status(missing_id, status_req, current_user=coordinator),
        service.delete_faq(missing_id, current_user=coordinator),
        service.get_admin_quiz_question(missing_id),
        service.update_quiz_question(missing_id, quiz_update, current_user=coordinator),
        service.update_quiz_question_status(missing_id, status_req, current_user=coordinator),
        service.delete_quiz_question(missing_id, current_user=coordinator),
        service.resolve_contact_message(
            missing_id, ContactMessageResolveRequest(is_resolved=True), current_user=coordinator
        ),
    ]
    for coro in missing_calls:
        with pytest.raises(AppError) as exc_info:
            await coro
        assert exc_info.value.status_code == 404
        assert exc_info.value.code == "resource_not_found"

    course = await service.create_course(
        CourseInfoCreate(
            slug="dsm",
            title="DSM",
            summary="Resumo",
            graduate_profile="Perfil",
            duration_semesters=6,
            shifts=["Noturno"],
            admission_forms=["Vestibular"],
        ),
        current_user=coordinator,
    )
    curriculum = await service.create_curriculum(
        CurriculumSubjectCreate(
            code="DSM001",
            name="Algoritmos",
            semester=1,
            workload_hours=80,
            description="Ementa",
        ),
        current_user=coordinator,
    )
    project = await service.create_project(
        ProjectCreate(
            title="Proj",
            summary="Sum",
            description="Desc",
            technologies=["Python"],
            semester_label="1º Sem",
            authors=["Ana"],
        ),
        current_user=coordinator,
    )
    testimonial = await service.create_testimonial(
        TestimonialCreate(
            author_name="Ana",
            author_role="estudante",
            quote="Muito bom.",
        ),
        current_user=coordinator,
    )
    event = await service.create_event(
        EventCreate(
            title="Evento",
            description="Desc",
            event_type="palestra",
            location_name="Auditório",
            starts_at=starts,
            ends_at=starts + timedelta(hours=1),
        ),
        current_user=coordinator,
    )
    faq = await service.create_faq(
        FaqCreate(question="Q?", answer="A"),
        current_user=coordinator,
    )
    quiz = await service.create_quiz_question(
        QuizQuestionCreate(prompt="Pergunta?", display_order=1, options=quiz_options),
        current_user=coordinator,
    )

    async def _return_none(*_args, **_kwargs):
        return None

    for method_name in (
        "update_course",
        "update_course_status",
        "update_curriculum",
        "update_curriculum_status",
        "update_project",
        "update_project_status",
        "update_testimonial",
        "update_testimonial_status",
        "update_event",
        "update_event_status",
        "update_faq",
        "update_faq_status",
        "update_quiz_question",
        "update_quiz_question_status",
    ):
        monkeypatch.setattr(repo, method_name, _return_none)

    concurrent_calls = [
        service.update_course(course.id, course_update, current_user=coordinator),
        service.update_course_status(course.id, status_req, current_user=coordinator),
        service.update_curriculum(curriculum.id, curriculum_update, current_user=coordinator),
        service.update_curriculum_status(curriculum.id, status_req, current_user=coordinator),
        service.update_project(project.id, project_update, current_user=coordinator),
        service.update_project_status(project.id, status_req, current_user=coordinator),
        service.update_testimonial(testimonial.id, testimonial_update, current_user=coordinator),
        service.update_testimonial_status(testimonial.id, status_req, current_user=coordinator),
        service.update_event(event.id, event_update, current_user=coordinator),
        service.update_event_status(event.id, status_req, current_user=coordinator),
        service.update_faq(faq.id, faq_update, current_user=coordinator),
        service.update_faq_status(faq.id, status_req, current_user=coordinator),
        service.update_quiz_question(quiz.id, quiz_update, current_user=coordinator),
        service.update_quiz_question_status(quiz.id, status_req, current_user=coordinator),
    ]
    for coro in concurrent_calls:
        with pytest.raises(AppError) as exc_info:
            await coro
        assert exc_info.value.status_code == 404
        assert exc_info.value.code == "resource_not_found"
