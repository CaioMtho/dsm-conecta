from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, status

from gateway.dependencies import DbPoolDep
from gateway.repositories.visitor_interactions_repo import ContactMessagesRepository
from gateway.schemas.common import ErrorResponse
from gateway.schemas.visitor_interactions import (
    ContactMessageCreate,
    ContactMessageCreatedResponse,
)
from gateway.services.contact_messages_service import ContactMessagesService

router = APIRouter(
    prefix="/api/v1",
    tags=["Visitor Interactions"],
)


def get_contact_messages_service(pool: DbPoolDep) -> ContactMessagesService:
    return ContactMessagesService(repo=ContactMessagesRepository(pool))


ContactMessagesServiceDep = Annotated[
    ContactMessagesService, Depends(get_contact_messages_service)
]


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
