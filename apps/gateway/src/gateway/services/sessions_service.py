from __future__ import annotations

from uuid import UUID

from gateway.repositories.visitor_interactions_repo import SessionsRepositoryProtocol
from gateway.schemas.visitor_interactions import (
    SessionDeletionCounts,
    SessionDeletionResponse,
    SessionEventCheckinOut,
    SessionHistoryResponse,
    SessionQuizSubmissionOut,
    SessionTelemetryEventOut,
)


class SessionsService:
    def __init__(self, *, repo: SessionsRepositoryProtocol) -> None:
        self._repo = repo

    async def get_history(
        self, session_id: UUID, *, limit: int = 50
    ) -> SessionHistoryResponse:
        record = await self._repo.get_session_history(session_id, limit=limit)
        return SessionHistoryResponse(
            session_id=session_id,
            telemetry_events=[
                SessionTelemetryEventOut(
                    event_id=item.event_id,
                    timestamp=item.timestamp,
                    source=item.source,
                    category=item.category,
                    payload=item.payload,
                )
                for item in record.telemetry_events
            ],
            event_checkins=[
                SessionEventCheckinOut(
                    checkin_id=item.checkin_id,
                    event_id=item.event_id,
                    event_title=item.event_title,
                    method=item.method,
                    checked_in_at=item.checked_in_at,
                )
                for item in record.event_checkins
            ],
            quiz_submissions=[
                SessionQuizSubmissionOut(
                    submission_id=item.submission_id,
                    dominant_profile=item.dominant_profile,
                    percentages=item.percentages,
                    submitted_at=item.submitted_at,
                )
                for item in record.quiz_submissions
            ],
        )

    async def delete_session(self, session_id: UUID) -> SessionDeletionResponse:
        deleted = await self._repo.delete_session_data(session_id)
        return SessionDeletionResponse(
            session_id=session_id,
            deleted=SessionDeletionCounts(
                telemetry_events=deleted.telemetry_events,
                event_checkins=deleted.event_checkins,
                quiz_submissions=deleted.quiz_submissions,
                unlinked_contact_messages=deleted.unlinked_contact_messages,
            ),
        )
