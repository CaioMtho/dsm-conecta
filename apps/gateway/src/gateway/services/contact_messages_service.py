from __future__ import annotations

from gateway.repositories.visitor_interactions_repo import (
    ContactMessagesRepositoryProtocol,
)
from gateway.schemas.visitor_interactions import (
    ContactMessageCreate,
    ContactMessageCreatedResponse,
)


class ContactMessagesService:
    def __init__(self, *, repo: ContactMessagesRepositoryProtocol) -> None:
        self._repo = repo

    async def submit_message(
        self, payload: ContactMessageCreate
    ) -> ContactMessageCreatedResponse:
        created = await self._repo.create_contact_message(
            session_id=payload.session_id,
            sender_name=payload.sender_name,
            sender_email=str(payload.sender_email)
            if payload.sender_email is not None
            else None,
            subject=payload.subject,
            message=payload.message,
        )
        return ContactMessageCreatedResponse(
            id=created.id,
            created_at=created.created_at,
            status="received",
        )
