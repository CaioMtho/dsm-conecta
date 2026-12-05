from __future__ import annotations

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Query, status

from gateway.dependencies import DbPoolDep
from gateway.repositories.visitor_interactions_repo import (
    ContactMessagesRepository,
    EventCheckinsRepository,
    QuizRepository,
    SessionsRepository,
)
from gateway.schemas.common import ErrorResponse
from gateway.schemas.visitor_interactions import (
    ContactMessageCreate,
    ContactMessageCreatedResponse,
    EventCheckinRequest,
    EventCheckinResponse,
    QuizSubmissionCreate,
    QuizSubmissionResponse,
    SessionDeletionResponse,
    SessionHistoryResponse,
)
from gateway.services.checkin_service import EventCheckinService, default_utc_clock
from gateway.services.contact_messages_service import ContactMessagesService
from gateway.services.quiz_service import QuizService
from gateway.services.sessions_service import SessionsService

router = APIRouter(
    prefix="/api/v1",
    tags=["Visitor Interactions"],
)


def get_contact_messages_service(pool: DbPoolDep) -> ContactMessagesService:
    return ContactMessagesService(repo=ContactMessagesRepository(pool))


def get_quiz_service(pool: DbPoolDep) -> QuizService:
    return QuizService(repo=QuizRepository(pool))


def get_checkin_service(pool: DbPoolDep) -> EventCheckinService:
    return EventCheckinService(
        repo=EventCheckinsRepository(pool),
        clock=default_utc_clock,
    )


def get_sessions_service(pool: DbPoolDep) -> SessionsService:
    return SessionsService(repo=SessionsRepository(pool))


ContactMessagesServiceDep = Annotated[
    ContactMessagesService, Depends(get_contact_messages_service)
]
QuizServiceDep = Annotated[QuizService, Depends(get_quiz_service)]
EventCheckinServiceDep = Annotated[EventCheckinService, Depends(get_checkin_service)]
SessionsServiceDep = Annotated[SessionsService, Depends(get_sessions_service)]


@router.post(
    "/contact-messages",
    response_model=ContactMessageCreatedResponse,
    status_code=status.HTTP_201_CREATED,
    responses={
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Enviar dúvida à coordenação do curso (RF06)",
)
async def create_contact_message(
    payload: ContactMessageCreate,
    service: ContactMessagesServiceDep,
) -> ContactMessageCreatedResponse:
    return await service.submit_message(payload)


@router.post(
    "/quiz/submissions",
    response_model=QuizSubmissionResponse,
    status_code=status.HTTP_201_CREATED,
    responses={
        422: {
            "model": ErrorResponse,
            "description": (
                "Questionário indisponível, respostas incompletas/duplicadas "
                "ou alternativa inválida."
            ),
        },
    },
    summary="Submeter respostas do questionário vocacional (RF09, RN06)",
)
async def create_quiz_submission(
    payload: QuizSubmissionCreate,
    service: QuizServiceDep,
) -> QuizSubmissionResponse:
    return await service.submit_quiz(payload)


@router.post(
    "/events/{event_id}/check-in",
    response_model=EventCheckinResponse,
    status_code=status.HTTP_201_CREATED,
    responses={
        400: {"model": ErrorResponse, "description": "QR token inválido."},
        404: {"model": ErrorResponse, "description": "Evento não encontrado."},
        409: {"model": ErrorResponse, "description": "Check-in duplicado (RN05)."},
        422: {
            "model": ErrorResponse,
            "description": (
                "Fora da janela temporal (RN03), fora do geofence (RN04), "
                "geolocalização indisponível ou erro de validação."
            ),
        },
    },
    summary="Registrar presença em evento via QR code ou geolocalização (RF10, RF11)",
)
async def create_event_checkin(
    event_id: UUID,
    payload: EventCheckinRequest,
    service: EventCheckinServiceDep,
) -> EventCheckinResponse:
    return await service.register_checkin(event_id=event_id, payload=payload)


@router.get(
    "/sessions/{session_id}/history",
    response_model=SessionHistoryResponse,
    responses={
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Consultar histórico de dados da sessão do visitante (RF12, RN02)",
)
async def get_session_history(
    session_id: UUID,
    service: SessionsServiceDep,
    limit: Annotated[int, Query(ge=1, le=200)] = 50,
) -> SessionHistoryResponse:
    return await service.get_history(session_id, limit=limit)


@router.delete(
    "/sessions/{session_id}",
    response_model=SessionDeletionResponse,
    responses={
        422: {"model": ErrorResponse, "description": "Erro de validação."},
    },
    summary="Excluir dados da sessão do visitante conforme LGPD (RF12, RN02)",
)
async def delete_session(
    session_id: UUID,
    service: SessionsServiceDep,
) -> SessionDeletionResponse:
    return await service.delete_session(session_id)
