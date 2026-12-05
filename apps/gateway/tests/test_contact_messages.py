from __future__ import annotations

from datetime import UTC, datetime
from uuid import UUID, uuid4

import pytest
from gateway.config import GatewaySettings
from gateway.main import create_app
from gateway.repositories.visitor_interactions_repo import ContactMessageCreatedRecord
from gateway.routers.visitor_interactions import get_contact_messages_service
from gateway.schemas.visitor_interactions import ContactMessageCreate
from gateway.services.contact_messages_service import ContactMessagesService
from httpx import ASGITransport, AsyncClient


class InMemoryContactMessagesRepository:
    def __init__(self) -> None:
        self.messages: list[dict] = []

    async def create_contact_message(
        self,
        *,
        session_id: UUID | None,
        sender_name: str | None,
        sender_email: str | None,
        subject: str,
        message: str,
    ) -> ContactMessageCreatedRecord:
        record_id = uuid4()
        created_at = datetime.now(UTC)
        self.messages.append(
            {
                "id": record_id,
                "session_id": session_id,
                "sender_name": sender_name,
                "sender_email": sender_email,
                "subject": subject,
                "message": message,
                "created_at": created_at,
            }
        )
        return ContactMessageCreatedRecord(id=record_id, created_at=created_at)


@pytest.fixture
def contact_repo() -> InMemoryContactMessagesRepository:
    return InMemoryContactMessagesRepository()


@pytest.fixture
def contact_service(
    contact_repo: InMemoryContactMessagesRepository,
) -> ContactMessagesService:
    return ContactMessagesService(repo=contact_repo)


@pytest.fixture
async def contact_client(
    test_settings: GatewaySettings,
    contact_service: ContactMessagesService,
):
    app = create_app(settings=test_settings, init_db=False)
    app.dependency_overrides[get_contact_messages_service] = lambda: contact_service
    transport = ASGITransport(app=app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        yield ac


async def test_contact_service_creates_message_with_all_fields(
    contact_service: ContactMessagesService,
    contact_repo: InMemoryContactMessagesRepository,
):
    session_id = uuid4()
    payload = ContactMessageCreate(
        session_id=session_id,
        sender_name="  Maria Silva  ",
        sender_email="maria@example.com",
        subject="  Dúvida sobre o vestibular  ",
        message="  Gostaria de saber quais são os turnos do curso DSM.  ",
    )

    result = await contact_service.submit_message(payload)

    assert result.status == "received"
    assert result.id == contact_repo.messages[0]["id"]
    assert result.created_at == contact_repo.messages[0]["created_at"]
    assert contact_repo.messages[0]["session_id"] == session_id
    assert contact_repo.messages[0]["sender_name"] == "Maria Silva"
    assert contact_repo.messages[0]["sender_email"] == "maria@example.com"
    assert contact_repo.messages[0]["subject"] == "Dúvida sobre o vestibular"
    assert (
        contact_repo.messages[0]["message"]
        == "Gostaria de saber quais são os turnos do curso DSM."
    )


async def test_post_contact_message_returns_201_with_full_and_minimal_payloads(
    contact_client: AsyncClient,
    contact_repo: InMemoryContactMessagesRepository,
):
    session_id = uuid4()
    full_resp = await contact_client.post(
        "/api/v1/contact-messages",
        json={
            "session_id": str(session_id),
            "sender_name": "João Visitante",
            "sender_email": "joao@example.com",
            "subject": "Grade curricular",
            "message": "Quais disciplinas de desenvolvimento web existem no curso?",
        },
    )
    assert full_resp.status_code == 201
    full_body = full_resp.json()
    assert UUID(full_body["id"]) == contact_repo.messages[0]["id"]
    assert full_body["status"] == "received"
    assert datetime.fromisoformat(full_body["created_at"]).tzinfo is not None

    minimal_resp = await contact_client.post(
        "/api/v1/contact-messages",
        json={
            "session_id": None,
            "sender_name": "   ",
            "subject": "DSM",
            "message": "1234567890",
        },
    )
    assert minimal_resp.status_code == 201
    assert minimal_resp.json()["status"] == "received"
    assert contact_repo.messages[1]["session_id"] is None
    assert contact_repo.messages[1]["sender_name"] is None
    assert contact_repo.messages[1]["sender_email"] is None


@pytest.mark.parametrize("raw_email", ["", "   "])
async def test_post_contact_message_normalizes_blank_sender_email_to_none(
    contact_client: AsyncClient,
    contact_repo: InMemoryContactMessagesRepository,
    raw_email: str,
):
    resp = await contact_client.post(
        "/api/v1/contact-messages",
        json={
            "sender_email": raw_email,
            "subject": "Assunto",
            "message": "Mensagem válida com dez caracteres.",
        },
    )
    assert resp.status_code == 201
    assert contact_repo.messages[-1]["sender_email"] is None


@pytest.mark.parametrize(
    "payload",
    [
        {"subject": "ab", "message": "Mensagem válida com dez caracteres."},
        {"subject": "   ab   ", "message": "Mensagem válida com dez caracteres."},
        {"subject": "a" * 151, "message": "Mensagem válida com dez caracteres."},
        {"subject": "Assunto", "message": "curta"},
        {"subject": "Assunto", "message": "   curta   "},
        {"subject": "Assunto", "message": "m" * 2001},
        {
            "sender_name": "n" * 121,
            "subject": "Assunto",
            "message": "Mensagem válida com dez caracteres.",
        },
        {
            "sender_email": "email-invalido",
            "subject": "Assunto",
            "message": "Mensagem válida com dez caracteres.",
        },
        {
            "sender_email": 123,
            "subject": "Assunto",
            "message": "Mensagem válida com dez caracteres.",
        },
        {
            "session_id": "nao-e-uuid",
            "subject": "Assunto",
            "message": "Mensagem válida com dez caracteres.",
        },
    ],
)
async def test_post_contact_message_validation_errors(
    contact_client: AsyncClient,
    payload: dict,
):
    resp = await contact_client.post("/api/v1/contact-messages", json=payload)
    assert resp.status_code == 422
    assert resp.json()["error"]["code"] == "validation_error"


async def test_post_contact_message_accepts_max_boundary_lengths(
    contact_client: AsyncClient,
):
    resp = await contact_client.post(
        "/api/v1/contact-messages",
        json={
            "sender_name": "n" * 120,
            "sender_email": "visitante@fatec.sp.gov.br",
            "subject": "s" * 150,
            "message": "m" * 2000,
        },
    )
    assert resp.status_code == 201
    assert resp.json()["status"] == "received"
