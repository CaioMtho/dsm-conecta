from __future__ import annotations

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Query

from gateway.schemas.common import ErrorResponse, PaginatedResponse
from gateway.schemas.content import (
    AuthorRole,
    CourseInfoPublicOut,
    CurriculumSubjectPublicOut,
    EventPublicOut,
    EventType,
    FaqPublicOut,
    ProjectPublicOut,
    QuizQuestionPublicOut,
    TestimonialPublicOut,
)
from gateway.services.content_service import ContentServiceDep

router = APIRouter(prefix="/api/v1", tags=["Public Content"])

_VALIDATION_RESPONSE = {
    422: {"model": ErrorResponse, "description": "Erro de validação."},
}
_DETAIL_RESPONSES = {
    404: {"model": ErrorResponse, "description": "Recurso não encontrado."},
    422: {"model": ErrorResponse, "description": "Erro de validação."},
}

LimitQuery = Annotated[int, Query(ge=1, le=100)]
OffsetQuery = Annotated[int, Query(ge=0)]


@router.get(
    "/course",
    response_model=CourseInfoPublicOut,
    responses={
        404: {
            "model": ErrorResponse,
            "description": "Nenhum registro publicado do curso encontrado.",
        },
    },
    summary="Obter informações públicas mais recentes do curso DSM",
)
async def get_public_course(
    content_service: ContentServiceDep,
) -> CourseInfoPublicOut:
    return await content_service.get_public_course()


@router.get(
    "/curriculum",
    response_model=PaginatedResponse[CurriculumSubjectPublicOut],
    responses=_VALIDATION_RESPONSE,
    summary="Listar grade curricular publicada do curso DSM",
)
async def list_public_curriculum(
    content_service: ContentServiceDep,
    semester: Annotated[int | None, Query(ge=1, le=6)] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[CurriculumSubjectPublicOut]:
    return await content_service.list_public_curriculum(
        semester=semester, limit=limit, offset=offset
    )


@router.get(
    "/projects",
    response_model=PaginatedResponse[ProjectPublicOut],
    responses=_VALIDATION_RESPONSE,
    summary="Listar projetos acadêmicos publicados",
)
async def list_public_projects(
    content_service: ContentServiceDep,
    technology: Annotated[
        str | None, Query(min_length=1, max_length=64, pattern=r"\S")
    ] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[ProjectPublicOut]:
    return await content_service.list_public_projects(
        technology=technology.strip() if technology is not None else None,
        limit=limit,
        offset=offset,
    )


@router.get(
    "/projects/{project_id}",
    response_model=ProjectPublicOut,
    responses=_DETAIL_RESPONSES,
    summary="Obter detalhes de um projeto publicado",
)
async def get_public_project(
    project_id: UUID,
    content_service: ContentServiceDep,
) -> ProjectPublicOut:
    return await content_service.get_public_project(project_id)


@router.get(
    "/testimonials",
    response_model=PaginatedResponse[TestimonialPublicOut],
    responses=_VALIDATION_RESPONSE,
    summary="Listar depoimentos publicados de estudantes e egressos",
)
async def list_public_testimonials(
    content_service: ContentServiceDep,
    author_role: Annotated[AuthorRole | None, Query()] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[TestimonialPublicOut]:
    return await content_service.list_public_testimonials(
        author_role=author_role, limit=limit, offset=offset
    )


@router.get(
    "/events",
    response_model=PaginatedResponse[EventPublicOut],
    responses=_VALIDATION_RESPONSE,
    summary="Listar eventos publicados (sem exposição de qr_token)",
)
async def list_public_events(
    content_service: ContentServiceDep,
    upcoming: Annotated[bool, Query()] = False,
    event_type: Annotated[EventType | None, Query()] = None,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[EventPublicOut]:
    return await content_service.list_public_events(
        upcoming=upcoming, event_type=event_type, limit=limit, offset=offset
    )


@router.get(
    "/events/{event_id}",
    response_model=EventPublicOut,
    responses=_DETAIL_RESPONSES,
    summary="Obter detalhes de um evento publicado (sem exposição de qr_token)",
)
async def get_public_event(
    event_id: UUID,
    content_service: ContentServiceDep,
) -> EventPublicOut:
    return await content_service.get_public_event(event_id)


@router.get(
    "/faqs",
    response_model=PaginatedResponse[FaqPublicOut],
    responses=_VALIDATION_RESPONSE,
    summary="Listar perguntas frequentes publicadas",
)
async def list_public_faqs(
    content_service: ContentServiceDep,
    limit: LimitQuery = 20,
    offset: OffsetQuery = 0,
) -> PaginatedResponse[FaqPublicOut]:
    return await content_service.list_public_faqs(limit=limit, offset=offset)


@router.get(
    "/quiz/questions",
    response_model=list[QuizQuestionPublicOut],
    summary="Listar questões publicadas do quiz vocacional (sem pesos)",
)
async def list_public_quiz_questions(
    content_service: ContentServiceDep,
) -> list[QuizQuestionPublicOut]:
    return await content_service.list_public_quiz_questions()
