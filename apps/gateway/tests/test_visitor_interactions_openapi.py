from __future__ import annotations

from datetime import UTC
from uuid import uuid4

from gateway.routers.visitor_interactions import (
    get_checkin_service,
    get_contact_messages_service,
    get_quiz_service,
    get_sessions_service,
)
from gateway.services.checkin_service import default_utc_clock
from httpx import AsyncClient


async def test_visitor_interactions_openapi_contract_and_di_factories(
    client: AsyncClient,
    fake_pool,
):
    now = default_utc_clock()
    assert now.tzinfo == UTC

    assert get_contact_messages_service(fake_pool) is not None
    assert get_quiz_service(fake_pool) is not None
    assert get_checkin_service(fake_pool) is not None
    assert get_sessions_service(fake_pool) is not None

    resp = await client.get("/openapi.json")
    assert resp.status_code == 200
    spec = resp.json()

    paths = spec["paths"]
    assert "post" in paths["/api/v1/contact-messages"]
    assert "post" in paths["/api/v1/quiz/submissions"]
    assert "post" in paths["/api/v1/events/{event_id}/check-in"]
    assert "get" in paths["/api/v1/sessions/{session_id}/history"]
    assert "delete" in paths["/api/v1/sessions/{session_id}"]

    for path, method in (
        ("/api/v1/contact-messages", "post"),
        ("/api/v1/quiz/submissions", "post"),
        ("/api/v1/events/{event_id}/check-in", "post"),
        ("/api/v1/sessions/{session_id}/history", "get"),
        ("/api/v1/sessions/{session_id}", "delete"),
    ):
        op = paths[path][method]
        assert op["tags"] == ["Visitor Interactions"]
        assert "422" in op["responses"]

    schemas = spec["components"]["schemas"]
    assert "HTTPValidationError" not in schemas
    for schema_name in (
        "ContactMessageCreate",
        "ContactMessageCreatedResponse",
        "QuizSubmissionCreate",
        "QuizSubmissionResponse",
        "QrCodeCheckinRequest",
        "GeolocationCheckinRequest",
        "EventCheckinResponse",
        "SessionHistoryResponse",
        "SessionDeletionResponse",
    ):
        assert "example" in schemas[schema_name], f"Falta example em {schema_name}"

    missing_pool_resp = await client.post(
        f"/api/v1/events/{uuid4()}/check-in",
        json={"session_id": "invalid", "method": "qr_code", "qr_token": "x"},
    )
    assert missing_pool_resp.status_code == 422
    assert missing_pool_resp.json()["error"]["code"] == "validation_error"
