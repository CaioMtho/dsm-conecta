from __future__ import annotations

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Query, Response, status

from gateway.dependencies import enforce_https_admin, require_roles
from gateway.schemas.auth import AdminUserOut
from gateway.schemas.common import ErrorResponse, PaginatedResponse
from gateway.schemas.content import (
    ContactMessageAdminOut,
    ContactMessageResolveRequest,
    ContentStatus,
    CourseInfoAdminOut,
    CourseInfoCreate,
    CourseInfoUpdate,
    CurriculumSubjectAdminOut,
    CurriculumSubjectCreate,
    CurriculumSubjectUpdate,
    EventAdminOut,
    EventCreate,
    EventUpdate,
    FaqAdminOut,
    FaqCreate,
    FaqUpdate,
    ProjectAdminOut,
    ProjectCreate,
    ProjectUpdate,
    QuizQuestionAdminOut,
    QuizQuestionCreate,
    QuizQuestionUpdate,
    StatusUpdateRequest,
    TestimonialAdminOut,
    TestimonialCreate,
    TestimonialUpdate,
)
from gateway.services.content_service import ContentServiceDep

StaffDep = Annotated[AdminUserOut, Depends(require_roles("editor", "coordenador"))]
CoordinatorDep = Annotated[AdminUserOut, Depends(require_roles("coordenador"))]

LimitQuery = Annotated[int, Query(ge=1, le=100)]
OffsetQuery = Annotated[int, Query(ge=0)]

router = APIRouter(
    prefix="/api/v1/admin",
    tags=["Admin Content"],
    dependencies=[Depends(enforce_https_admin)],
)

_ADMIN_LIST_RESPONSES = {
    401: {"model": ErrorResponse, "description": "Não autenticado."},
    403: {
        "model": ErrorResponse,
        "description": "Permissões insuficientes ou HTTPS obrigatório.",
    },
    422: {"model": ErrorResponse, "description": "Erro de validação."},
}

_ADMIN_ITEM_RESPONSES = {
    401: {"model": ErrorResponse, "description": "Não autenticado."},
    403: {
        "model": ErrorResponse,
        "description": "Permissões insuficientes ou HTTPS obrigatório.",
    },
    404: {"model": ErrorResponse, "description": "Recurso não encontrado."},
    422: {"model": ErrorResponse, "description": "Erro de validação."},
}

_ADMIN_WRITE_CONFLICT_RESPONSES = {
    **_ADMIN_ITEM_RESPONSES,
    409: {"model": ErrorResponse, "description": "Conflito de unicidade."},
}

_ADMIN_CREATE_CONFLICT_RESPONSES = {
    **_ADMIN_LIST_RESPONSES,
    409: {"model": ErrorResponse, "description": "Conflito de unicidade."},
}



@router.get(
    "/course",
    response_model=PaginatedResponse[CourseInfoAdminOut],
    responses=_ADMIN_LIST_RESPONSES,
    summary="Listar registros administrativos de informações do curso",
)
async def list_admin_courses(
    _user: StaffDep,
    content_service: ContentServiceDep,
    status_filter: Annotated[ContentStatus | None, Query(alias="status")] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[CourseInfoAdminOut]:
    return await content_service.list_admin_courses(
        status=status_filter, limit=limit, offset=offset
    )


@router.get(
    "/course/{course_id}",
    response_model=CourseInfoAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Obter registro administrativo de curso por ID",
)
async def get_admin_course(
    course_id: UUID,
    _user: StaffDep,
    content_service: ContentServiceDep,
) -> CourseInfoAdminOut:
    return await content_service.get_admin_course(course_id)


@router.post(
    "/course",
    response_model=CourseInfoAdminOut,
    status_code=status.HTTP_201_CREATED,
    responses=_ADMIN_CREATE_CONFLICT_RESPONSES,
    summary="Criar registro de informações do curso",
)
async def create_admin_course(
    payload: CourseInfoCreate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> CourseInfoAdminOut:
    return await content_service.create_course(payload, current_user=current_user)


@router.put(
    "/course/{course_id}",
    response_model=CourseInfoAdminOut,
    responses=_ADMIN_WRITE_CONFLICT_RESPONSES,
    summary="Atualizar registro de informações do curso",
)
async def update_admin_course(
    course_id: UUID,
    payload: CourseInfoUpdate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> CourseInfoAdminOut:
    return await content_service.update_course(
        course_id, payload, current_user=current_user
    )


@router.patch(
    "/course/{course_id}/status",
    response_model=CourseInfoAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Alterar status de aprovação de informações do curso",
)
async def update_admin_course_status(
    course_id: UUID,
    payload: StatusUpdateRequest,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> CourseInfoAdminOut:
    return await content_service.update_course_status(
        course_id, payload, current_user=current_user
    )


@router.delete(
    "/course/{course_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Excluir registro de informações do curso (somente coordenador)",
)
async def delete_admin_course(
    course_id: UUID,
    coordinator: CoordinatorDep,
    content_service: ContentServiceDep,
) -> Response:
    await content_service.delete_course(course_id, current_user=coordinator)
    return Response(status_code=status.HTTP_204_NO_CONTENT)



@router.get(
    "/curriculum",
    response_model=PaginatedResponse[CurriculumSubjectAdminOut],
    responses=_ADMIN_LIST_RESPONSES,
    summary="Listar disciplinas administrativas da grade curricular",
)
async def list_admin_curriculum(
    _user: StaffDep,
    content_service: ContentServiceDep,
    status_filter: Annotated[ContentStatus | None, Query(alias="status")] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[CurriculumSubjectAdminOut]:
    return await content_service.list_admin_curriculum(
        status=status_filter, limit=limit, offset=offset
    )


@router.get(
    "/curriculum/{subject_id}",
    response_model=CurriculumSubjectAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Obter disciplina administrativa por ID",
)
async def get_admin_curriculum(
    subject_id: UUID,
    _user: StaffDep,
    content_service: ContentServiceDep,
) -> CurriculumSubjectAdminOut:
    return await content_service.get_admin_curriculum(subject_id)


@router.post(
    "/curriculum",
    response_model=CurriculumSubjectAdminOut,
    status_code=status.HTTP_201_CREATED,
    responses=_ADMIN_CREATE_CONFLICT_RESPONSES,
    summary="Criar disciplina da grade curricular",
)
async def create_admin_curriculum(
    payload: CurriculumSubjectCreate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> CurriculumSubjectAdminOut:
    return await content_service.create_curriculum(payload, current_user=current_user)


@router.put(
    "/curriculum/{subject_id}",
    response_model=CurriculumSubjectAdminOut,
    responses=_ADMIN_WRITE_CONFLICT_RESPONSES,
    summary="Atualizar disciplina da grade curricular",
)
async def update_admin_curriculum(
    subject_id: UUID,
    payload: CurriculumSubjectUpdate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> CurriculumSubjectAdminOut:
    return await content_service.update_curriculum(
        subject_id, payload, current_user=current_user
    )


@router.patch(
    "/curriculum/{subject_id}/status",
    response_model=CurriculumSubjectAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Alterar status de aprovação de uma disciplina",
)
async def update_admin_curriculum_status(
    subject_id: UUID,
    payload: StatusUpdateRequest,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> CurriculumSubjectAdminOut:
    return await content_service.update_curriculum_status(
        subject_id, payload, current_user=current_user
    )


@router.delete(
    "/curriculum/{subject_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Excluir disciplina (somente coordenador)",
)
async def delete_admin_curriculum(
    subject_id: UUID,
    coordinator: CoordinatorDep,
    content_service: ContentServiceDep,
) -> Response:
    await content_service.delete_curriculum(subject_id, current_user=coordinator)
    return Response(status_code=status.HTTP_204_NO_CONTENT)



@router.get(
    "/projects",
    response_model=PaginatedResponse[ProjectAdminOut],
    responses=_ADMIN_LIST_RESPONSES,
    summary="Listar projetos acadêmicos administrativos",
)
async def list_admin_projects(
    _user: StaffDep,
    content_service: ContentServiceDep,
    status_filter: Annotated[ContentStatus | None, Query(alias="status")] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[ProjectAdminOut]:
    return await content_service.list_admin_projects(
        status=status_filter, limit=limit, offset=offset
    )


@router.get(
    "/projects/{project_id}",
    response_model=ProjectAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Obter projeto acadêmico administrativo por ID",
)
async def get_admin_project(
    project_id: UUID,
    _user: StaffDep,
    content_service: ContentServiceDep,
) -> ProjectAdminOut:
    return await content_service.get_admin_project(project_id)


@router.post(
    "/projects",
    response_model=ProjectAdminOut,
    status_code=status.HTTP_201_CREATED,
    responses=_ADMIN_LIST_RESPONSES,
    summary="Criar projeto acadêmico",
)
async def create_admin_project(
    payload: ProjectCreate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> ProjectAdminOut:
    return await content_service.create_project(payload, current_user=current_user)


@router.put(
    "/projects/{project_id}",
    response_model=ProjectAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Atualizar projeto acadêmico",
)
async def update_admin_project(
    project_id: UUID,
    payload: ProjectUpdate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> ProjectAdminOut:
    return await content_service.update_project(
        project_id, payload, current_user=current_user
    )


@router.patch(
    "/projects/{project_id}/status",
    response_model=ProjectAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Alterar status de aprovação de um projeto acadêmico",
)
async def update_admin_project_status(
    project_id: UUID,
    payload: StatusUpdateRequest,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> ProjectAdminOut:
    return await content_service.update_project_status(
        project_id, payload, current_user=current_user
    )


@router.delete(
    "/projects/{project_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Excluir projeto acadêmico (somente coordenador)",
)
async def delete_admin_project(
    project_id: UUID,
    coordinator: CoordinatorDep,
    content_service: ContentServiceDep,
) -> Response:
    await content_service.delete_project(project_id, current_user=coordinator)
    return Response(status_code=status.HTTP_204_NO_CONTENT)



@router.get(
    "/testimonials",
    response_model=PaginatedResponse[TestimonialAdminOut],
    responses=_ADMIN_LIST_RESPONSES,
    summary="Listar depoimentos administrativos",
)
async def list_admin_testimonials(
    _user: StaffDep,
    content_service: ContentServiceDep,
    status_filter: Annotated[ContentStatus | None, Query(alias="status")] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[TestimonialAdminOut]:
    return await content_service.list_admin_testimonials(
        status=status_filter, limit=limit, offset=offset
    )


@router.get(
    "/testimonials/{testimonial_id}",
    response_model=TestimonialAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Obter depoimento administrativo por ID",
)
async def get_admin_testimonial(
    testimonial_id: UUID,
    _user: StaffDep,
    content_service: ContentServiceDep,
) -> TestimonialAdminOut:
    return await content_service.get_admin_testimonial(testimonial_id)


@router.post(
    "/testimonials",
    response_model=TestimonialAdminOut,
    status_code=status.HTTP_201_CREATED,
    responses=_ADMIN_LIST_RESPONSES,
    summary="Criar depoimento",
)
async def create_admin_testimonial(
    payload: TestimonialCreate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> TestimonialAdminOut:
    return await content_service.create_testimonial(payload, current_user=current_user)


@router.put(
    "/testimonials/{testimonial_id}",
    response_model=TestimonialAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Atualizar depoimento",
)
async def update_admin_testimonial(
    testimonial_id: UUID,
    payload: TestimonialUpdate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> TestimonialAdminOut:
    return await content_service.update_testimonial(
        testimonial_id, payload, current_user=current_user
    )


@router.patch(
    "/testimonials/{testimonial_id}/status",
    response_model=TestimonialAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Alterar status de aprovação de um depoimento",
)
async def update_admin_testimonial_status(
    testimonial_id: UUID,
    payload: StatusUpdateRequest,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> TestimonialAdminOut:
    return await content_service.update_testimonial_status(
        testimonial_id, payload, current_user=current_user
    )


@router.delete(
    "/testimonials/{testimonial_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Excluir depoimento (somente coordenador)",
)
async def delete_admin_testimonial(
    testimonial_id: UUID,
    coordinator: CoordinatorDep,
    content_service: ContentServiceDep,
) -> Response:
    await content_service.delete_testimonial(testimonial_id, current_user=coordinator)
    return Response(status_code=status.HTTP_204_NO_CONTENT)



@router.get(
    "/events",
    response_model=PaginatedResponse[EventAdminOut],
    responses=_ADMIN_LIST_RESPONSES,
    summary="Listar eventos administrativos (inclui qr_token)",
)
async def list_admin_events(
    _user: StaffDep,
    content_service: ContentServiceDep,
    status_filter: Annotated[ContentStatus | None, Query(alias="status")] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[EventAdminOut]:
    return await content_service.list_admin_events(
        status=status_filter, limit=limit, offset=offset
    )


@router.get(
    "/events/{event_id}",
    response_model=EventAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Obter evento administrativo por ID (inclui qr_token)",
)
async def get_admin_event(
    event_id: UUID,
    _user: StaffDep,
    content_service: ContentServiceDep,
) -> EventAdminOut:
    return await content_service.get_admin_event(event_id)


@router.post(
    "/events",
    response_model=EventAdminOut,
    status_code=status.HTTP_201_CREATED,
    responses=_ADMIN_CREATE_CONFLICT_RESPONSES,
    summary="Criar evento (gera qr_token automaticamente quando omitido)",
)
async def create_admin_event(
    payload: EventCreate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> EventAdminOut:
    return await content_service.create_event(payload, current_user=current_user)


@router.put(
    "/events/{event_id}",
    response_model=EventAdminOut,
    responses=_ADMIN_WRITE_CONFLICT_RESPONSES,
    summary="Atualizar evento",
)
async def update_admin_event(
    event_id: UUID,
    payload: EventUpdate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> EventAdminOut:
    return await content_service.update_event(
        event_id, payload, current_user=current_user
    )


@router.patch(
    "/events/{event_id}/status",
    response_model=EventAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Alterar status de aprovação de um evento",
)
async def update_admin_event_status(
    event_id: UUID,
    payload: StatusUpdateRequest,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> EventAdminOut:
    return await content_service.update_event_status(
        event_id, payload, current_user=current_user
    )


@router.delete(
    "/events/{event_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Excluir evento (somente coordenador)",
)
async def delete_admin_event(
    event_id: UUID,
    coordinator: CoordinatorDep,
    content_service: ContentServiceDep,
) -> Response:
    await content_service.delete_event(event_id, current_user=coordinator)
    return Response(status_code=status.HTTP_204_NO_CONTENT)



@router.get(
    "/faqs",
    response_model=PaginatedResponse[FaqAdminOut],
    responses=_ADMIN_LIST_RESPONSES,
    summary="Listar perguntas frequentes administrativas",
)
async def list_admin_faqs(
    _user: StaffDep,
    content_service: ContentServiceDep,
    status_filter: Annotated[ContentStatus | None, Query(alias="status")] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[FaqAdminOut]:
    return await content_service.list_admin_faqs(
        status=status_filter, limit=limit, offset=offset
    )


@router.get(
    "/faqs/{faq_id}",
    response_model=FaqAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Obter FAQ administrativa por ID",
)
async def get_admin_faq(
    faq_id: UUID,
    _user: StaffDep,
    content_service: ContentServiceDep,
) -> FaqAdminOut:
    return await content_service.get_admin_faq(faq_id)


@router.post(
    "/faqs",
    response_model=FaqAdminOut,
    status_code=status.HTTP_201_CREATED,
    responses=_ADMIN_LIST_RESPONSES,
    summary="Criar pergunta frequente",
)
async def create_admin_faq(
    payload: FaqCreate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> FaqAdminOut:
    return await content_service.create_faq(payload, current_user=current_user)


@router.put(
    "/faqs/{faq_id}",
    response_model=FaqAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Atualizar pergunta frequente",
)
async def update_admin_faq(
    faq_id: UUID,
    payload: FaqUpdate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> FaqAdminOut:
    return await content_service.update_faq(faq_id, payload, current_user=current_user)


@router.patch(
    "/faqs/{faq_id}/status",
    response_model=FaqAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Alterar status de aprovação de uma FAQ",
)
async def update_admin_faq_status(
    faq_id: UUID,
    payload: StatusUpdateRequest,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> FaqAdminOut:
    return await content_service.update_faq_status(
        faq_id, payload, current_user=current_user
    )


@router.delete(
    "/faqs/{faq_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Excluir pergunta frequente (somente coordenador)",
)
async def delete_admin_faq(
    faq_id: UUID,
    coordinator: CoordinatorDep,
    content_service: ContentServiceDep,
) -> Response:
    await content_service.delete_faq(faq_id, current_user=coordinator)
    return Response(status_code=status.HTTP_204_NO_CONTENT)



@router.get(
    "/quiz/questions",
    response_model=PaginatedResponse[QuizQuestionAdminOut],
    responses=_ADMIN_LIST_RESPONSES,
    summary="Listar questões administrativas do quiz vocacional (inclui pesos)",
)
async def list_admin_quiz_questions(
    _user: StaffDep,
    content_service: ContentServiceDep,
    status_filter: Annotated[ContentStatus | None, Query(alias="status")] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[QuizQuestionAdminOut]:
    return await content_service.list_admin_quiz_questions(
        status=status_filter, limit=limit, offset=offset
    )


@router.get(
    "/quiz/questions/{question_id}",
    response_model=QuizQuestionAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Obter questão administrativa do quiz por ID (inclui pesos)",
)
async def get_admin_quiz_question(
    question_id: UUID,
    _user: StaffDep,
    content_service: ContentServiceDep,
) -> QuizQuestionAdminOut:
    return await content_service.get_admin_quiz_question(question_id)


@router.post(
    "/quiz/questions",
    response_model=QuizQuestionAdminOut,
    status_code=status.HTTP_201_CREATED,
    responses=_ADMIN_LIST_RESPONSES,
    summary="Criar questão do quiz vocacional com alternativas e pesos",
)
async def create_admin_quiz_question(
    payload: QuizQuestionCreate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> QuizQuestionAdminOut:
    return await content_service.create_quiz_question(
        payload, current_user=current_user
    )


@router.put(
    "/quiz/questions/{question_id}",
    response_model=QuizQuestionAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Atualizar questão do quiz vocacional e substituir alternativas",
)
async def update_admin_quiz_question(
    question_id: UUID,
    payload: QuizQuestionUpdate,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> QuizQuestionAdminOut:
    return await content_service.update_quiz_question(
        question_id, payload, current_user=current_user
    )


@router.patch(
    "/quiz/questions/{question_id}/status",
    response_model=QuizQuestionAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Alterar status de aprovação de uma questão do quiz",
)
async def update_admin_quiz_question_status(
    question_id: UUID,
    payload: StatusUpdateRequest,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> QuizQuestionAdminOut:
    return await content_service.update_quiz_question_status(
        question_id, payload, current_user=current_user
    )


@router.delete(
    "/quiz/questions/{question_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Excluir questão do quiz vocacional (somente coordenador)",
)
async def delete_admin_quiz_question(
    question_id: UUID,
    coordinator: CoordinatorDep,
    content_service: ContentServiceDep,
) -> Response:
    await content_service.delete_quiz_question(question_id, current_user=coordinator)
    return Response(status_code=status.HTTP_204_NO_CONTENT)



@router.get(
    "/contact-messages",
    response_model=PaginatedResponse[ContactMessageAdminOut],
    responses=_ADMIN_LIST_RESPONSES,
    summary="Listar dúvidas enviadas por visitantes",
)
async def list_admin_contact_messages(
    _user: StaffDep,
    content_service: ContentServiceDep,
    is_resolved: Annotated[bool | None, Query()] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[ContactMessageAdminOut]:
    return await content_service.list_contact_messages(
        is_resolved=is_resolved, limit=limit, offset=offset
    )


@router.patch(
    "/contact-messages/{message_id}/resolve",
    response_model=ContactMessageAdminOut,
    responses=_ADMIN_ITEM_RESPONSES,
    summary="Marcar ou reabrir dúvida de visitante",
)
async def resolve_admin_contact_message(
    message_id: UUID,
    payload: ContactMessageResolveRequest,
    current_user: StaffDep,
    content_service: ContentServiceDep,
) -> ContactMessageAdminOut:
    return await content_service.resolve_contact_message(
        message_id, payload, current_user=current_user
    )
