from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, status

from gateway.dependencies import DbPoolDep
from gateway.repositories.visitor_interactions_repo import (
    ContactMessagesRepository,
    QuizRepository,
)
from gateway.schemas.common import ErrorResponse
from gateway.schemas.visitor_interactions import (
    ContactMessageCreate,
    ContactMessageCreatedResponse,
    QuizSubmissionCreate,
    QuizSubmissionResponse,
)
from gateway.services.contact_messages_service import ContactMessagesService
from gateway.services.quiz_service import QuizService

router = APIRouter(
    prefix="/api/v1",
    tags=["Visitor Interactions"],
)


def get_contact_messages_service(pool: DbPoolDep) -> ContactMessagesService:
    return ContactMessagesService(repo=ContactMessagesRepository(pool))


def get_quiz_service(pool: DbPoolDep) -> QuizService:
    return QuizService(repo=QuizRepository(pool))


ContactMessagesServiceDep = Annotated[
    ContactMessagesService, Depends(get_contact_messages_service)
]
QuizServiceDep = Annotated[QuizService, Depends(get_quiz_service)]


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
