from __future__ import annotations

from datetime import UTC, datetime, timedelta
from uuid import uuid4

import pytest
from gateway.schemas.content import (
    ContactMessageResolveRequest,
    CourseInfoCreate,
    CurriculumSubjectCreate,
    EventAdminOut,
    EventCreate,
    EventPublicOut,
    EventUpdate,
    FaqCreate,
    ProjectCreate,
    QuizOptionAdminOut,
    QuizOptionInput,
    QuizOptionPublicOut,
    QuizQuestionCreate,
    QuizQuestionUpdate,
    StatusUpdateRequest,
    TestimonialCreate,
)
from pydantic import ValidationError


def test_event_create_and_update_validate_time_window():
    starts = datetime(2026, 11, 22, 10, 0, tzinfo=UTC)
    valid = EventCreate(
        title="Feira Tecnológica DSM",
        description="Apresentação dos projetos integradores.",
        event_type="feira",
        location_name="Fatec Franca",
        latitude=-20.5386,
        longitude=-47.4008,
        starts_at=starts,
        ends_at=starts + timedelta(hours=2),
    )
    assert valid.status == "pendente_aprovacao"
    assert valid.qr_token is None

    for bad_end in (starts, starts - timedelta(minutes=30)):
        with pytest.raises(ValidationError):
            EventCreate(
                title="Evento inválido",
                description="Descrição",
                event_type="palestra",
                location_name="Auditório",
                starts_at=starts,
                ends_at=bad_end,
            )

        with pytest.raises(ValidationError):
            EventUpdate(
                title="Evento inválido",
                description="Descrição",
                event_type="palestra",
                location_name="Auditório",
                starts_at=starts,
                ends_at=bad_end,
            )


def test_event_normalizes_naive_datetimes_to_utc():
    naive_start = datetime.fromisoformat("2026-11-22T10:00:00")
    aware_end = datetime(2026, 11, 22, 12, 0, tzinfo=UTC)
    event = EventCreate(
        title="Palestra",
        description="Descrição",
        event_type="palestra",
        location_name="Auditório",
        starts_at=naive_start,
        ends_at=aware_end,
    )
    assert event.starts_at.tzinfo == UTC
    assert event.ends_at.tzinfo == UTC


def test_event_public_schema_never_exposes_qr_token():
    now = datetime.now(UTC)
    payload = {
        "id": uuid4(),
        "title": "Vestibular DSM",
        "description": "Prova do vestibular.",
        "event_type": "vestibular",
        "location_name": "Campus Central",
        "latitude": -20.5,
        "longitude": -47.4,
        "starts_at": now,
        "ends_at": now + timedelta(hours=4),
        "qr_token": "super-secret-qr-token",
        "status": "publicado",
        "created_by": uuid4(),
        "approved_by": uuid4(),
        "approved_at": now,
        "created_at": now,
        "updated_at": now,
    }
    public = EventPublicOut.model_validate(payload)
    admin = EventAdminOut.model_validate(payload)

    assert "qr_token" not in public.model_dump()
    assert "qr_token" not in EventPublicOut.model_fields
    assert admin.qr_token == "super-secret-qr-token"


def test_quiz_question_validation_rules():
    valid_option_a = QuizOptionInput(
        label="Interfaces web e mobile",
        display_order=1,
        weight_frontend_mobile=3,
        weight_backend_dados=0,
        weight_infra_iot=0,
        weight_fullstack=1,
    )
    valid_option_b = QuizOptionInput(
        label="APIs e bancos de dados",
        display_order=2,
        weight_frontend_mobile=0,
        weight_backend_dados=3,
        weight_infra_iot=0,
        weight_fullstack=1,
    )

    question = QuizQuestionCreate(
        prompt="O que mais chama sua atenção em tecnologia?",
        display_order=1,
        options=[valid_option_a, valid_option_b],
    )
    assert question.status == "pendente_aprovacao"
    assert len(question.options) == 2

    with pytest.raises(ValidationError):
        QuizQuestionCreate(
            prompt="Apenas uma alternativa",
            display_order=1,
            options=[valid_option_a],
        )

    with pytest.raises(ValidationError):
        QuizQuestionUpdate(
            prompt="Sem alternativas suficientes",
            display_order=1,
            options=[],
        )

    with pytest.raises(ValidationError):
        QuizOptionInput(
            label="Pesos zerados",
            display_order=1,
            weight_frontend_mobile=0,
            weight_backend_dados=0,
            weight_infra_iot=0,
            weight_fullstack=0,
        )

    with pytest.raises(ValidationError):
        QuizOptionInput(
            label="Peso negativo",
            display_order=1,
            weight_frontend_mobile=-1,
            weight_backend_dados=2,
            weight_infra_iot=0,
            weight_fullstack=0,
        )


def test_quiz_option_public_schema_never_exposes_weights():
    data = {
        "id": uuid4(),
        "label": "Construir sistemas embarcados",
        "display_order": 3,
        "weight_frontend_mobile": 0,
        "weight_backend_dados": 1,
        "weight_infra_iot": 3,
        "weight_fullstack": 0,
    }
    public = QuizOptionPublicOut.model_validate(data)
    admin = QuizOptionAdminOut.model_validate(data)

    dumped = public.model_dump()
    assert set(dumped.keys()) == {"id", "label", "display_order"}
    for field in (
        "weight_frontend_mobile",
        "weight_backend_dados",
        "weight_infra_iot",
        "weight_fullstack",
    ):
        assert field not in QuizOptionPublicOut.model_fields
    assert admin.weight_infra_iot == 3


def test_other_content_schemas_defaults_and_constraints():
    course = CourseInfoCreate(
        slug=" dsm-fatec ",
        title=" Desenvolvimento de Software Multiplataforma ",
        summary=" Curso superior de tecnologia. ",
        graduate_profile=" Profissional full-stack. ",
        duration_semesters=6,
        shifts=["Noturno"],
        admission_forms=["Vestibular Fatec"],
    )
    assert course.slug == "dsm-fatec"
    assert course.status == "pendente_aprovacao"

    with pytest.raises(ValidationError):
        CurriculumSubjectCreate(
            code="DSM001",
            name="Algoritmos",
            semester=7,
            workload_hours=80,
            description="Ementa",
        )

    with pytest.raises(ValidationError):
        TestimonialCreate(
            author_name="Maria",
            author_role="visitante",  # type: ignore[arg-type]
            quote="Excelente curso.",
        )

    project = ProjectCreate(
        title="DSM Conecta",
        summary="Plataforma de divulgação",
        description="Descrição completa",
        technologies=["Python", "Flutter"],
        semester_label="4º Semestre",
        authors=["Equipe DSM"],
    )
    assert project.status == "pendente_aprovacao"

    faq = FaqCreate(question="Como ingressar?", answer="Via vestibular.")
    assert faq.display_order == 0
    assert faq.status == "pendente_aprovacao"

    status_req = StatusUpdateRequest(status="publicado")
    assert status_req.status == "publicado"

    resolve_req = ContactMessageResolveRequest(is_resolved=True)
    assert resolve_req.is_resolved is True


def test_string_list_validators_reject_non_strings_and_strip_whitespace():
    course_base = {
        "slug": "dsm-fatec",
        "title": "DSM",
        "summary": "Resumo",
        "graduate_profile": "Perfil",
        "duration_semesters": 6,
    }
    course = CourseInfoCreate(
        **course_base,
        shifts=["  Noturno ", "   ", "Matutino"],
        admission_forms=[" Vestibular ", ""],
    )
    assert course.shifts == ["Noturno", "Matutino"]
    assert course.admission_forms == ["Vestibular"]

    with pytest.raises(ValidationError):
        CourseInfoCreate(**course_base, shifts=[123])  # type: ignore[list-item]

    with pytest.raises(ValidationError):
        CourseInfoCreate(**course_base, admission_forms=[None])  # type: ignore[list-item]

    project_base = {
        "title": "DSM Conecta",
        "summary": "Plataforma",
        "description": "Descrição",
        "semester_label": "4º Semestre",
    }
    project = ProjectCreate(
        **project_base,
        technologies=[" Python ", "   ", "FastAPI"],
        authors=[" Equipe  ", ""],
    )
    assert project.technologies == ["Python", "FastAPI"]
    assert project.authors == ["Equipe"]

    with pytest.raises(ValidationError):
        ProjectCreate(**project_base, technologies=[123])  # type: ignore[list-item]

    with pytest.raises(ValidationError):
        ProjectCreate(**project_base, authors=[{"name": "A"}])  # type: ignore[list-item]
