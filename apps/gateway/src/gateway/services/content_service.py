from __future__ import annotations

import secrets
from datetime import UTC, datetime
from typing import Annotated
from uuid import UUID

from fastapi import Depends

from gateway.dependencies import DbPoolDep
from gateway.errors import AppError
from gateway.repositories.content_repo import (
    ContentRepository,
    ContentRepositoryProtocol,
)
from gateway.schemas.auth import AdminUserOut
from gateway.schemas.common import PaginatedResponse
from gateway.schemas.content import (
    AuthorRole,
    ContactMessageAdminOut,
    ContactMessageResolveRequest,
    ContentStatus,
    CourseInfoAdminOut,
    CourseInfoCreate,
    CourseInfoPublicOut,
    CourseInfoUpdate,
    CurriculumSubjectAdminOut,
    CurriculumSubjectCreate,
    CurriculumSubjectPublicOut,
    CurriculumSubjectUpdate,
    EventAdminOut,
    EventCreate,
    EventPublicOut,
    EventType,
    EventUpdate,
    FaqAdminOut,
    FaqCreate,
    FaqPublicOut,
    FaqUpdate,
    ProjectAdminOut,
    ProjectCreate,
    ProjectPublicOut,
    ProjectUpdate,
    QuizQuestionAdminOut,
    QuizQuestionCreate,
    QuizQuestionPublicOut,
    QuizQuestionUpdate,
    StatusUpdateRequest,
    TestimonialAdminOut,
    TestimonialCreate,
    TestimonialPublicOut,
    TestimonialUpdate,
)


def _not_found(message: str) -> AppError:
    return AppError(
        status_code=404,
        code="resource_not_found",
        message=message,
    )


def _forbidden(message: str) -> AppError:
    return AppError(
        status_code=403,
        code="insufficient_permissions",
        message=message,
    )


class ContentService:
    def __init__(self, *, repo: ContentRepositoryProtocol) -> None:
        self._repo = repo

    @staticmethod
    def _resolve_create_workflow(
        requested_status: ContentStatus, current_user: AdminUserOut
    ) -> tuple[ContentStatus, UUID | None, datetime | None]:
        if current_user.role == "editor":
            if requested_status not in ("rascunho", "pendente_aprovacao"):
                raise _forbidden(
                    "Editores podem criar itens apenas com status rascunho ou pendente_aprovacao."
                )
            return requested_status, None, None

        if requested_status == "publicado":
            return "publicado", current_user.id, datetime.now(UTC)
        return requested_status, None, None

    @staticmethod
    def _resolve_update_workflow(
        existing_status: str,
        existing_approved_by: UUID | None,
        existing_approved_at: datetime | None,
        current_user: AdminUserOut,
    ) -> tuple[str, UUID | None, datetime | None]:
        if current_user.role == "editor" and existing_status == "publicado":
            return "pendente_aprovacao", None, None
        return existing_status, existing_approved_by, existing_approved_at

    @staticmethod
    def _resolve_status_transition(
        existing_status: str,
        existing_approved_by: UUID | None,
        existing_approved_at: datetime | None,
        target_status: ContentStatus,
        current_user: AdminUserOut,
    ) -> tuple[ContentStatus, UUID | None, datetime | None]:
        if current_user.role == "editor":
            if (
                existing_status == "rascunho"
                and target_status == "pendente_aprovacao"
            ):
                return "pendente_aprovacao", None, None
            raise _forbidden(
                "Editores só podem transicionar itens de rascunho para pendente_aprovacao."
            )

        if target_status == "publicado":
            return "publicado", current_user.id, datetime.now(UTC)
        if target_status in ("rascunho", "pendente_aprovacao"):
            return target_status, None, None
        return target_status, existing_approved_by, existing_approved_at

    @staticmethod
    def _ensure_coordinator_for_delete(current_user: AdminUserOut) -> None:
        if current_user.role != "coordenador":
            raise _forbidden(
                "Apenas coordenadores podem excluir registros administrativos."
            )


    async def get_public_course(self) -> CourseInfoPublicOut:
        record = await self._repo.get_latest_published_course()
        if record is None:
            raise _not_found("Nenhuma informação publicada do curso encontrada.")
        return CourseInfoPublicOut.model_validate(record)

    async def list_public_curriculum(
        self,
        *,
        semester: int | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[CurriculumSubjectPublicOut]:
        records, total = await self._repo.list_curriculum(
            status="publicado",
            semester=semester,
            limit=limit,
            offset=offset,
        )
        return PaginatedResponse[CurriculumSubjectPublicOut](
            items=[CurriculumSubjectPublicOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def list_public_projects(
        self,
        *,
        technology: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[ProjectPublicOut]:
        records, total = await self._repo.list_projects(
            status="publicado",
            technology=technology,
            limit=limit,
            offset=offset,
        )
        return PaginatedResponse[ProjectPublicOut](
            items=[ProjectPublicOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def get_public_project(self, project_id: UUID) -> ProjectPublicOut:
        record = await self._repo.get_project_by_id(project_id, only_published=True)
        if record is None:
            raise _not_found("Projeto não encontrado.")
        return ProjectPublicOut.model_validate(record)

    async def list_public_testimonials(
        self,
        *,
        author_role: AuthorRole | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[TestimonialPublicOut]:
        records, total = await self._repo.list_testimonials(
            status="publicado",
            author_role=author_role,
            limit=limit,
            offset=offset,
        )
        return PaginatedResponse[TestimonialPublicOut](
            items=[TestimonialPublicOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def list_public_events(
        self,
        *,
        upcoming: bool = False,
        event_type: EventType | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[EventPublicOut]:
        records, total = await self._repo.list_events(
            status="publicado",
            upcoming=upcoming,
            event_type=event_type,
            limit=limit,
            offset=offset,
        )
        return PaginatedResponse[EventPublicOut](
            items=[EventPublicOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def get_public_event(self, event_id: UUID) -> EventPublicOut:
        record = await self._repo.get_event_by_id(event_id, only_published=True)
        if record is None:
            raise _not_found("Evento não encontrado.")
        return EventPublicOut.model_validate(record)

    async def list_public_faqs(
        self,
        *,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[FaqPublicOut]:
        records, total = await self._repo.list_faqs(
            status="publicado",
            limit=limit,
            offset=offset,
        )
        return PaginatedResponse[FaqPublicOut](
            items=[FaqPublicOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def list_public_quiz_questions(self) -> list[QuizQuestionPublicOut]:
        records = await self._repo.list_published_quiz_questions()
        return [QuizQuestionPublicOut.model_validate(r) for r in records]


    async def list_admin_courses(
        self,
        *,
        status: ContentStatus | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[CourseInfoAdminOut]:
        records, total = await self._repo.list_courses(
            status=status, limit=limit, offset=offset
        )
        return PaginatedResponse[CourseInfoAdminOut](
            items=[CourseInfoAdminOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def get_admin_course(self, course_id: UUID) -> CourseInfoAdminOut:
        record = await self._repo.get_course_by_id(course_id)
        if record is None:
            raise _not_found("Registro de curso não encontrado.")
        return CourseInfoAdminOut.model_validate(record)

    async def create_course(
        self, payload: CourseInfoCreate, *, current_user: AdminUserOut
    ) -> CourseInfoAdminOut:
        status, approved_by, approved_at = self._resolve_create_workflow(
            payload.status, current_user
        )
        record = await self._repo.create_course(
            slug=payload.slug,
            title=payload.title,
            summary=payload.summary,
            graduate_profile=payload.graduate_profile,
            duration_semesters=payload.duration_semesters,
            shifts=payload.shifts,
            admission_forms=payload.admission_forms,
            status=status,
            created_by=current_user.id,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return CourseInfoAdminOut.model_validate(record)

    async def update_course(
        self,
        course_id: UUID,
        payload: CourseInfoUpdate,
        *,
        current_user: AdminUserOut,
    ) -> CourseInfoAdminOut:
        existing = await self._repo.get_course_by_id(course_id)
        if existing is None:
            raise _not_found("Registro de curso não encontrado.")
        status, approved_by, approved_at = self._resolve_update_workflow(
            existing.status, existing.approved_by, existing.approved_at, current_user
        )
        updated = await self._repo.update_course(
            course_id,
            slug=payload.slug,
            title=payload.title,
            summary=payload.summary,
            graduate_profile=payload.graduate_profile,
            duration_semesters=payload.duration_semesters,
            shifts=payload.shifts,
            admission_forms=payload.admission_forms,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Registro de curso não encontrado.")
        return CourseInfoAdminOut.model_validate(updated)

    async def update_course_status(
        self,
        course_id: UUID,
        payload: StatusUpdateRequest,
        *,
        current_user: AdminUserOut,
    ) -> CourseInfoAdminOut:
        existing = await self._repo.get_course_by_id(course_id)
        if existing is None:
            raise _not_found("Registro de curso não encontrado.")
        status, approved_by, approved_at = self._resolve_status_transition(
            existing.status,
            existing.approved_by,
            existing.approved_at,
            payload.status,
            current_user,
        )
        updated = await self._repo.update_course_status(
            course_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Registro de curso não encontrado.")
        return CourseInfoAdminOut.model_validate(updated)

    async def delete_course(
        self, course_id: UUID, *, current_user: AdminUserOut
    ) -> None:
        self._ensure_coordinator_for_delete(current_user)
        deleted = await self._repo.delete_course(course_id)
        if not deleted:
            raise _not_found("Registro de curso não encontrado.")


    async def list_admin_curriculum(
        self,
        *,
        status: ContentStatus | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[CurriculumSubjectAdminOut]:
        records, total = await self._repo.list_curriculum(
            status=status, limit=limit, offset=offset
        )
        return PaginatedResponse[CurriculumSubjectAdminOut](
            items=[CurriculumSubjectAdminOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def get_admin_curriculum(
        self, subject_id: UUID
    ) -> CurriculumSubjectAdminOut:
        record = await self._repo.get_curriculum_by_id(subject_id)
        if record is None:
            raise _not_found("Disciplina não encontrada.")
        return CurriculumSubjectAdminOut.model_validate(record)

    async def create_curriculum(
        self, payload: CurriculumSubjectCreate, *, current_user: AdminUserOut
    ) -> CurriculumSubjectAdminOut:
        status, approved_by, approved_at = self._resolve_create_workflow(
            payload.status, current_user
        )
        record = await self._repo.create_curriculum(
            code=payload.code,
            name=payload.name,
            semester=payload.semester,
            workload_hours=payload.workload_hours,
            description=payload.description,
            status=status,
            created_by=current_user.id,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return CurriculumSubjectAdminOut.model_validate(record)

    async def update_curriculum(
        self,
        subject_id: UUID,
        payload: CurriculumSubjectUpdate,
        *,
        current_user: AdminUserOut,
    ) -> CurriculumSubjectAdminOut:
        existing = await self._repo.get_curriculum_by_id(subject_id)
        if existing is None:
            raise _not_found("Disciplina não encontrada.")
        status, approved_by, approved_at = self._resolve_update_workflow(
            existing.status, existing.approved_by, existing.approved_at, current_user
        )
        updated = await self._repo.update_curriculum(
            subject_id,
            code=payload.code,
            name=payload.name,
            semester=payload.semester,
            workload_hours=payload.workload_hours,
            description=payload.description,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Disciplina não encontrada.")
        return CurriculumSubjectAdminOut.model_validate(updated)

    async def update_curriculum_status(
        self,
        subject_id: UUID,
        payload: StatusUpdateRequest,
        *,
        current_user: AdminUserOut,
    ) -> CurriculumSubjectAdminOut:
        existing = await self._repo.get_curriculum_by_id(subject_id)
        if existing is None:
            raise _not_found("Disciplina não encontrada.")
        status, approved_by, approved_at = self._resolve_status_transition(
            existing.status,
            existing.approved_by,
            existing.approved_at,
            payload.status,
            current_user,
        )
        updated = await self._repo.update_curriculum_status(
            subject_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Disciplina não encontrada.")
        return CurriculumSubjectAdminOut.model_validate(updated)

    async def delete_curriculum(
        self, subject_id: UUID, *, current_user: AdminUserOut
    ) -> None:
        self._ensure_coordinator_for_delete(current_user)
        deleted = await self._repo.delete_curriculum(subject_id)
        if not deleted:
            raise _not_found("Disciplina não encontrada.")


    async def list_admin_projects(
        self,
        *,
        status: ContentStatus | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[ProjectAdminOut]:
        records, total = await self._repo.list_projects(
            status=status, limit=limit, offset=offset
        )
        return PaginatedResponse[ProjectAdminOut](
            items=[ProjectAdminOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def get_admin_project(self, project_id: UUID) -> ProjectAdminOut:
        record = await self._repo.get_project_by_id(project_id, only_published=False)
        if record is None:
            raise _not_found("Projeto não encontrado.")
        return ProjectAdminOut.model_validate(record)

    async def create_project(
        self, payload: ProjectCreate, *, current_user: AdminUserOut
    ) -> ProjectAdminOut:
        status, approved_by, approved_at = self._resolve_create_workflow(
            payload.status, current_user
        )
        record = await self._repo.create_project(
            title=payload.title,
            summary=payload.summary,
            description=payload.description,
            image_url=payload.image_url,
            technologies=payload.technologies,
            semester_label=payload.semester_label,
            authors=payload.authors,
            repository_url=payload.repository_url,
            status=status,
            created_by=current_user.id,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return ProjectAdminOut.model_validate(record)

    async def update_project(
        self,
        project_id: UUID,
        payload: ProjectUpdate,
        *,
        current_user: AdminUserOut,
    ) -> ProjectAdminOut:
        existing = await self._repo.get_project_by_id(project_id, only_published=False)
        if existing is None:
            raise _not_found("Projeto não encontrado.")
        status, approved_by, approved_at = self._resolve_update_workflow(
            existing.status, existing.approved_by, existing.approved_at, current_user
        )
        updated = await self._repo.update_project(
            project_id,
            title=payload.title,
            summary=payload.summary,
            description=payload.description,
            image_url=payload.image_url,
            technologies=payload.technologies,
            semester_label=payload.semester_label,
            authors=payload.authors,
            repository_url=payload.repository_url,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Projeto não encontrado.")
        return ProjectAdminOut.model_validate(updated)

    async def update_project_status(
        self,
        project_id: UUID,
        payload: StatusUpdateRequest,
        *,
        current_user: AdminUserOut,
    ) -> ProjectAdminOut:
        existing = await self._repo.get_project_by_id(project_id, only_published=False)
        if existing is None:
            raise _not_found("Projeto não encontrado.")
        status, approved_by, approved_at = self._resolve_status_transition(
            existing.status,
            existing.approved_by,
            existing.approved_at,
            payload.status,
            current_user,
        )
        updated = await self._repo.update_project_status(
            project_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Projeto não encontrado.")
        return ProjectAdminOut.model_validate(updated)

    async def delete_project(
        self, project_id: UUID, *, current_user: AdminUserOut
    ) -> None:
        self._ensure_coordinator_for_delete(current_user)
        deleted = await self._repo.delete_project(project_id)
        if not deleted:
            raise _not_found("Projeto não encontrado.")


    async def list_admin_testimonials(
        self,
        *,
        status: ContentStatus | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[TestimonialAdminOut]:
        records, total = await self._repo.list_testimonials(
            status=status, limit=limit, offset=offset
        )
        return PaginatedResponse[TestimonialAdminOut](
            items=[TestimonialAdminOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def get_admin_testimonial(
        self, testimonial_id: UUID
    ) -> TestimonialAdminOut:
        record = await self._repo.get_testimonial_by_id(testimonial_id)
        if record is None:
            raise _not_found("Depoimento não encontrado.")
        return TestimonialAdminOut.model_validate(record)

    async def create_testimonial(
        self, payload: TestimonialCreate, *, current_user: AdminUserOut
    ) -> TestimonialAdminOut:
        status, approved_by, approved_at = self._resolve_create_workflow(
            payload.status, current_user
        )
        record = await self._repo.create_testimonial(
            author_name=payload.author_name,
            author_role=payload.author_role,
            graduation_year=payload.graduation_year,
            quote=payload.quote,
            photo_url=payload.photo_url,
            status=status,
            created_by=current_user.id,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return TestimonialAdminOut.model_validate(record)

    async def update_testimonial(
        self,
        testimonial_id: UUID,
        payload: TestimonialUpdate,
        *,
        current_user: AdminUserOut,
    ) -> TestimonialAdminOut:
        existing = await self._repo.get_testimonial_by_id(testimonial_id)
        if existing is None:
            raise _not_found("Depoimento não encontrado.")
        status, approved_by, approved_at = self._resolve_update_workflow(
            existing.status, existing.approved_by, existing.approved_at, current_user
        )
        updated = await self._repo.update_testimonial(
            testimonial_id,
            author_name=payload.author_name,
            author_role=payload.author_role,
            graduation_year=payload.graduation_year,
            quote=payload.quote,
            photo_url=payload.photo_url,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Depoimento não encontrado.")
        return TestimonialAdminOut.model_validate(updated)

    async def update_testimonial_status(
        self,
        testimonial_id: UUID,
        payload: StatusUpdateRequest,
        *,
        current_user: AdminUserOut,
    ) -> TestimonialAdminOut:
        existing = await self._repo.get_testimonial_by_id(testimonial_id)
        if existing is None:
            raise _not_found("Depoimento não encontrado.")
        status, approved_by, approved_at = self._resolve_status_transition(
            existing.status,
            existing.approved_by,
            existing.approved_at,
            payload.status,
            current_user,
        )
        updated = await self._repo.update_testimonial_status(
            testimonial_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Depoimento não encontrado.")
        return TestimonialAdminOut.model_validate(updated)

    async def delete_testimonial(
        self, testimonial_id: UUID, *, current_user: AdminUserOut
    ) -> None:
        self._ensure_coordinator_for_delete(current_user)
        deleted = await self._repo.delete_testimonial(testimonial_id)
        if not deleted:
            raise _not_found("Depoimento não encontrado.")


    async def list_admin_events(
        self,
        *,
        status: ContentStatus | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[EventAdminOut]:
        records, total = await self._repo.list_events(
            status=status, limit=limit, offset=offset
        )
        return PaginatedResponse[EventAdminOut](
            items=[EventAdminOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def get_admin_event(self, event_id: UUID) -> EventAdminOut:
        record = await self._repo.get_event_by_id(event_id, only_published=False)
        if record is None:
            raise _not_found("Evento não encontrado.")
        return EventAdminOut.model_validate(record)

    async def create_event(
        self, payload: EventCreate, *, current_user: AdminUserOut
    ) -> EventAdminOut:
        status, approved_by, approved_at = self._resolve_create_workflow(
            payload.status, current_user
        )
        qr_token = payload.qr_token or secrets.token_urlsafe(24)
        record = await self._repo.create_event(
            title=payload.title,
            description=payload.description,
            event_type=payload.event_type,
            location_name=payload.location_name,
            latitude=payload.latitude,
            longitude=payload.longitude,
            starts_at=payload.starts_at,
            ends_at=payload.ends_at,
            qr_token=qr_token,
            status=status,
            created_by=current_user.id,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return EventAdminOut.model_validate(record)

    async def update_event(
        self,
        event_id: UUID,
        payload: EventUpdate,
        *,
        current_user: AdminUserOut,
    ) -> EventAdminOut:
        existing = await self._repo.get_event_by_id(event_id, only_published=False)
        if existing is None:
            raise _not_found("Evento não encontrado.")
        status, approved_by, approved_at = self._resolve_update_workflow(
            existing.status, existing.approved_by, existing.approved_at, current_user
        )
        qr_token = payload.qr_token or existing.qr_token
        updated = await self._repo.update_event(
            event_id,
            title=payload.title,
            description=payload.description,
            event_type=payload.event_type,
            location_name=payload.location_name,
            latitude=payload.latitude,
            longitude=payload.longitude,
            starts_at=payload.starts_at,
            ends_at=payload.ends_at,
            qr_token=qr_token,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Evento não encontrado.")
        return EventAdminOut.model_validate(updated)

    async def update_event_status(
        self,
        event_id: UUID,
        payload: StatusUpdateRequest,
        *,
        current_user: AdminUserOut,
    ) -> EventAdminOut:
        existing = await self._repo.get_event_by_id(event_id, only_published=False)
        if existing is None:
            raise _not_found("Evento não encontrado.")
        status, approved_by, approved_at = self._resolve_status_transition(
            existing.status,
            existing.approved_by,
            existing.approved_at,
            payload.status,
            current_user,
        )
        updated = await self._repo.update_event_status(
            event_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Evento não encontrado.")
        return EventAdminOut.model_validate(updated)

    async def delete_event(
        self, event_id: UUID, *, current_user: AdminUserOut
    ) -> None:
        self._ensure_coordinator_for_delete(current_user)
        deleted = await self._repo.delete_event(event_id)
        if not deleted:
            raise _not_found("Evento não encontrado.")


    async def list_admin_faqs(
        self,
        *,
        status: ContentStatus | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[FaqAdminOut]:
        records, total = await self._repo.list_faqs(
            status=status, limit=limit, offset=offset
        )
        return PaginatedResponse[FaqAdminOut](
            items=[FaqAdminOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def get_admin_faq(self, faq_id: UUID) -> FaqAdminOut:
        record = await self._repo.get_faq_by_id(faq_id)
        if record is None:
            raise _not_found("FAQ não encontrada.")
        return FaqAdminOut.model_validate(record)

    async def create_faq(
        self, payload: FaqCreate, *, current_user: AdminUserOut
    ) -> FaqAdminOut:
        status, approved_by, approved_at = self._resolve_create_workflow(
            payload.status, current_user
        )
        record = await self._repo.create_faq(
            question=payload.question,
            answer=payload.answer,
            display_order=payload.display_order,
            status=status,
            created_by=current_user.id,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return FaqAdminOut.model_validate(record)

    async def update_faq(
        self,
        faq_id: UUID,
        payload: FaqUpdate,
        *,
        current_user: AdminUserOut,
    ) -> FaqAdminOut:
        existing = await self._repo.get_faq_by_id(faq_id)
        if existing is None:
            raise _not_found("FAQ não encontrada.")
        status, approved_by, approved_at = self._resolve_update_workflow(
            existing.status, existing.approved_by, existing.approved_at, current_user
        )
        updated = await self._repo.update_faq(
            faq_id,
            question=payload.question,
            answer=payload.answer,
            display_order=payload.display_order,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("FAQ não encontrada.")
        return FaqAdminOut.model_validate(updated)

    async def update_faq_status(
        self,
        faq_id: UUID,
        payload: StatusUpdateRequest,
        *,
        current_user: AdminUserOut,
    ) -> FaqAdminOut:
        existing = await self._repo.get_faq_by_id(faq_id)
        if existing is None:
            raise _not_found("FAQ não encontrada.")
        status, approved_by, approved_at = self._resolve_status_transition(
            existing.status,
            existing.approved_by,
            existing.approved_at,
            payload.status,
            current_user,
        )
        updated = await self._repo.update_faq_status(
            faq_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("FAQ não encontrada.")
        return FaqAdminOut.model_validate(updated)

    async def delete_faq(
        self, faq_id: UUID, *, current_user: AdminUserOut
    ) -> None:
        self._ensure_coordinator_for_delete(current_user)
        deleted = await self._repo.delete_faq(faq_id)
        if not deleted:
            raise _not_found("FAQ não encontrada.")


    async def list_admin_quiz_questions(
        self,
        *,
        status: ContentStatus | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[QuizQuestionAdminOut]:
        records, total = await self._repo.list_quiz_questions(
            status=status, limit=limit, offset=offset
        )
        return PaginatedResponse[QuizQuestionAdminOut](
            items=[QuizQuestionAdminOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def get_admin_quiz_question(
        self, question_id: UUID
    ) -> QuizQuestionAdminOut:
        record = await self._repo.get_quiz_question_by_id(question_id)
        if record is None:
            raise _not_found("Questão do quiz não encontrada.")
        return QuizQuestionAdminOut.model_validate(record)

    async def create_quiz_question(
        self, payload: QuizQuestionCreate, *, current_user: AdminUserOut
    ) -> QuizQuestionAdminOut:
        status, approved_by, approved_at = self._resolve_create_workflow(
            payload.status, current_user
        )
        record = await self._repo.create_quiz_question(
            prompt=payload.prompt,
            display_order=payload.display_order,
            options=payload.options,
            status=status,
            created_by=current_user.id,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return QuizQuestionAdminOut.model_validate(record)

    async def update_quiz_question(
        self,
        question_id: UUID,
        payload: QuizQuestionUpdate,
        *,
        current_user: AdminUserOut,
    ) -> QuizQuestionAdminOut:
        existing = await self._repo.get_quiz_question_by_id(question_id)
        if existing is None:
            raise _not_found("Questão do quiz não encontrada.")
        status, approved_by, approved_at = self._resolve_update_workflow(
            existing.status, existing.approved_by, existing.approved_at, current_user
        )
        updated = await self._repo.update_quiz_question(
            question_id,
            prompt=payload.prompt,
            display_order=payload.display_order,
            options=payload.options,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Questão do quiz não encontrada.")
        return QuizQuestionAdminOut.model_validate(updated)

    async def update_quiz_question_status(
        self,
        question_id: UUID,
        payload: StatusUpdateRequest,
        *,
        current_user: AdminUserOut,
    ) -> QuizQuestionAdminOut:
        existing = await self._repo.get_quiz_question_by_id(question_id)
        if existing is None:
            raise _not_found("Questão do quiz não encontrada.")
        status, approved_by, approved_at = self._resolve_status_transition(
            existing.status,
            existing.approved_by,
            existing.approved_at,
            payload.status,
            current_user,
        )
        updated = await self._repo.update_quiz_question_status(
            question_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if updated is None:
            raise _not_found("Questão do quiz não encontrada.")
        return QuizQuestionAdminOut.model_validate(updated)

    async def delete_quiz_question(
        self, question_id: UUID, *, current_user: AdminUserOut
    ) -> None:
        self._ensure_coordinator_for_delete(current_user)
        deleted = await self._repo.delete_quiz_question(question_id)
        if not deleted:
            raise _not_found("Questão do quiz não encontrada.")


    async def list_contact_messages(
        self,
        *,
        is_resolved: bool | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> PaginatedResponse[ContactMessageAdminOut]:
        records, total = await self._repo.list_contact_messages(
            is_resolved=is_resolved, limit=limit, offset=offset
        )
        return PaginatedResponse[ContactMessageAdminOut](
            items=[ContactMessageAdminOut.model_validate(r) for r in records],
            total=total,
            limit=limit,
            offset=offset,
        )

    async def resolve_contact_message(
        self,
        message_id: UUID,
        payload: ContactMessageResolveRequest,
        *,
        current_user: AdminUserOut,
    ) -> ContactMessageAdminOut:
        resolved_by = current_user.id if payload.is_resolved else None
        resolved_at = datetime.now(UTC) if payload.is_resolved else None
        updated = await self._repo.resolve_contact_message(
            message_id,
            is_resolved=payload.is_resolved,
            resolved_by=resolved_by,
            resolved_at=resolved_at,
        )
        if updated is None:
            raise _not_found("Mensagem de contato não encontrada.")
        return ContactMessageAdminOut.model_validate(updated)


def get_content_service(pool: DbPoolDep) -> ContentService:
    return ContentService(repo=ContentRepository(pool))


ContentServiceDep = Annotated[ContentService, Depends(get_content_service)]
