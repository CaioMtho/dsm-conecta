from __future__ import annotations

import json
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from datetime import datetime
from typing import Any, ClassVar, Protocol
from uuid import UUID

import asyncpg

from gateway.errors import AppError
from gateway.schemas.content import QuizOptionInput

_COURSE_COLUMNS = (
    "id, slug, title, summary, graduate_profile, duration_semesters, "
    "shifts, admission_forms, status, created_by, approved_by, approved_at, "
    "created_at, updated_at"
)
_CURRICULUM_COLUMNS = (
    "id, code, name, semester, workload_hours, description, status, "
    "created_by, approved_by, approved_at, created_at, updated_at"
)
_PROJECT_COLUMNS = (
    "id, title, summary, description, image_url, technologies, semester_label, "
    "authors, repository_url, status, created_by, approved_by, approved_at, "
    "created_at, updated_at"
)
_TESTIMONIAL_COLUMNS = (
    "id, author_name, author_role, graduation_year, quote, photo_url, status, "
    "created_by, approved_by, approved_at, created_at, updated_at"
)
_EVENT_COLUMNS = (
    "id, title, description, event_type, location_name, latitude, longitude, "
    "starts_at, ends_at, qr_token, status, created_by, approved_by, approved_at, "
    "created_at, updated_at"
)
_FAQ_COLUMNS = (
    "id, question, answer, display_order, status, created_by, approved_by, "
    "approved_at, created_at, updated_at"
)
_QUIZ_QUESTION_COLUMNS = (
    "id, prompt, display_order, status, created_by, approved_by, approved_at, "
    "created_at, updated_at"
)
_QUIZ_OPTION_COLUMNS = (
    "id, question_id, label, display_order, weight_frontend_mobile, "
    "weight_backend_dados, weight_infra_iot, weight_fullstack"
)
_CONTACT_MESSAGE_COLUMNS = (
    "id, session_id, sender_name, sender_email, subject, message, "
    "is_resolved, resolved_by, resolved_at, created_at"
)


def _parse_json_str_list(value: Any) -> list[str]:
    if isinstance(value, str):
        parsed = json.loads(value)
        return [str(item) for item in parsed] if isinstance(parsed, list) else []
    if isinstance(value, list):
        return [str(item) for item in value]
    return []


@dataclass(frozen=True)
class CourseInfoRecord:
    id: UUID
    slug: str
    title: str
    summary: str
    graduate_profile: str
    duration_semesters: int
    shifts: list[str]
    admission_forms: list[str]
    status: str
    created_by: UUID | None
    approved_by: UUID | None
    approved_at: datetime | None
    created_at: datetime
    updated_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> CourseInfoRecord:
        return cls(
            id=row["id"],
            slug=row["slug"],
            title=row["title"],
            summary=row["summary"],
            graduate_profile=row["graduate_profile"],
            duration_semesters=row["duration_semesters"],
            shifts=_parse_json_str_list(row["shifts"]),
            admission_forms=_parse_json_str_list(row["admission_forms"]),
            status=row["status"],
            created_by=row["created_by"],
            approved_by=row["approved_by"],
            approved_at=row["approved_at"],
            created_at=row["created_at"],
            updated_at=row["updated_at"],
        )


@dataclass(frozen=True)
class CurriculumSubjectRecord:
    id: UUID
    code: str
    name: str
    semester: int
    workload_hours: int
    description: str
    status: str
    created_by: UUID | None
    approved_by: UUID | None
    approved_at: datetime | None
    created_at: datetime
    updated_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> CurriculumSubjectRecord:
        return cls(
            id=row["id"],
            code=row["code"],
            name=row["name"],
            semester=row["semester"],
            workload_hours=row["workload_hours"],
            description=row["description"],
            status=row["status"],
            created_by=row["created_by"],
            approved_by=row["approved_by"],
            approved_at=row["approved_at"],
            created_at=row["created_at"],
            updated_at=row["updated_at"],
        )


@dataclass(frozen=True)
class ProjectRecord:
    id: UUID
    title: str
    summary: str
    description: str
    image_url: str | None
    technologies: list[str]
    semester_label: str
    authors: list[str]
    repository_url: str | None
    status: str
    created_by: UUID | None
    approved_by: UUID | None
    approved_at: datetime | None
    created_at: datetime
    updated_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> ProjectRecord:
        return cls(
            id=row["id"],
            title=row["title"],
            summary=row["summary"],
            description=row["description"],
            image_url=row["image_url"],
            technologies=_parse_json_str_list(row["technologies"]),
            semester_label=row["semester_label"],
            authors=_parse_json_str_list(row["authors"]),
            repository_url=row["repository_url"],
            status=row["status"],
            created_by=row["created_by"],
            approved_by=row["approved_by"],
            approved_at=row["approved_at"],
            created_at=row["created_at"],
            updated_at=row["updated_at"],
        )


@dataclass(frozen=True)
class TestimonialRecord:
    __test__: ClassVar[bool] = False

    id: UUID
    author_name: str
    author_role: str
    graduation_year: int | None
    quote: str
    photo_url: str | None
    status: str
    created_by: UUID | None
    approved_by: UUID | None
    approved_at: datetime | None
    created_at: datetime
    updated_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> TestimonialRecord:
        return cls(
            id=row["id"],
            author_name=row["author_name"],
            author_role=row["author_role"],
            graduation_year=row["graduation_year"],
            quote=row["quote"],
            photo_url=row["photo_url"],
            status=row["status"],
            created_by=row["created_by"],
            approved_by=row["approved_by"],
            approved_at=row["approved_at"],
            created_at=row["created_at"],
            updated_at=row["updated_at"],
        )


@dataclass(frozen=True)
class EventRecord:
    id: UUID
    title: str
    description: str
    event_type: str
    location_name: str
    latitude: float | None
    longitude: float | None
    starts_at: datetime
    ends_at: datetime
    qr_token: str
    status: str
    created_by: UUID | None
    approved_by: UUID | None
    approved_at: datetime | None
    created_at: datetime
    updated_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> EventRecord:
        return cls(
            id=row["id"],
            title=row["title"],
            description=row["description"],
            event_type=row["event_type"],
            location_name=row["location_name"],
            latitude=row["latitude"],
            longitude=row["longitude"],
            starts_at=row["starts_at"],
            ends_at=row["ends_at"],
            qr_token=row["qr_token"],
            status=row["status"],
            created_by=row["created_by"],
            approved_by=row["approved_by"],
            approved_at=row["approved_at"],
            created_at=row["created_at"],
            updated_at=row["updated_at"],
        )


@dataclass(frozen=True)
class FaqRecord:
    id: UUID
    question: str
    answer: str
    display_order: int
    status: str
    created_by: UUID | None
    approved_by: UUID | None
    approved_at: datetime | None
    created_at: datetime
    updated_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> FaqRecord:
        return cls(
            id=row["id"],
            question=row["question"],
            answer=row["answer"],
            display_order=row["display_order"],
            status=row["status"],
            created_by=row["created_by"],
            approved_by=row["approved_by"],
            approved_at=row["approved_at"],
            created_at=row["created_at"],
            updated_at=row["updated_at"],
        )


@dataclass(frozen=True)
class QuizOptionRecord:
    id: UUID
    question_id: UUID
    label: str
    display_order: int
    weight_frontend_mobile: int
    weight_backend_dados: int
    weight_infra_iot: int
    weight_fullstack: int

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> QuizOptionRecord:
        return cls(
            id=row["id"],
            question_id=row["question_id"],
            label=row["label"],
            display_order=row["display_order"],
            weight_frontend_mobile=row["weight_frontend_mobile"],
            weight_backend_dados=row["weight_backend_dados"],
            weight_infra_iot=row["weight_infra_iot"],
            weight_fullstack=row["weight_fullstack"],
        )


@dataclass(frozen=True)
class QuizQuestionRecord:
    id: UUID
    prompt: str
    display_order: int
    status: str
    created_by: UUID | None
    approved_by: UUID | None
    approved_at: datetime | None
    created_at: datetime
    updated_at: datetime
    options: list[QuizOptionRecord]

    @classmethod
    def from_row(
        cls,
        row: Mapping[str, Any],
        options: list[QuizOptionRecord],
    ) -> QuizQuestionRecord:
        return cls(
            id=row["id"],
            prompt=row["prompt"],
            display_order=row["display_order"],
            status=row["status"],
            created_by=row["created_by"],
            approved_by=row["approved_by"],
            approved_at=row["approved_at"],
            created_at=row["created_at"],
            updated_at=row["updated_at"],
            options=options,
        )


@dataclass(frozen=True)
class ContactMessageRecord:
    id: UUID
    session_id: UUID | None
    sender_name: str | None
    sender_email: str | None
    subject: str
    message: str
    is_resolved: bool
    resolved_by: UUID | None
    resolved_at: datetime | None
    created_at: datetime

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> ContactMessageRecord:
        return cls(
            id=row["id"],
            session_id=row["session_id"],
            sender_name=row["sender_name"],
            sender_email=row["sender_email"],
            subject=row["subject"],
            message=row["message"],
            is_resolved=row["is_resolved"],
            resolved_by=row["resolved_by"],
            resolved_at=row["resolved_at"],
            created_at=row["created_at"],
        )


class ContentRepositoryProtocol(Protocol):
    async def get_latest_published_course(self) -> CourseInfoRecord | None: ...
    async def list_courses(
        self, *, status: str | None = None, limit: int = 20, offset: int = 0
    ) -> tuple[list[CourseInfoRecord], int]: ...
    async def get_course_by_id(self, course_id: UUID) -> CourseInfoRecord | None: ...
    async def create_course(
        self,
        *,
        slug: str,
        title: str,
        summary: str,
        graduate_profile: str,
        duration_semesters: int,
        shifts: list[str],
        admission_forms: list[str],
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CourseInfoRecord: ...
    async def update_course(
        self,
        course_id: UUID,
        *,
        slug: str,
        title: str,
        summary: str,
        graduate_profile: str,
        duration_semesters: int,
        shifts: list[str],
        admission_forms: list[str],
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CourseInfoRecord | None: ...
    async def update_course_status(
        self,
        course_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CourseInfoRecord | None: ...
    async def delete_course(self, course_id: UUID) -> bool: ...

    async def list_curriculum(
        self,
        *,
        status: str | None = None,
        semester: int | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[CurriculumSubjectRecord], int]: ...
    async def get_curriculum_by_id(
        self, subject_id: UUID
    ) -> CurriculumSubjectRecord | None: ...
    async def create_curriculum(
        self,
        *,
        code: str,
        name: str,
        semester: int,
        workload_hours: int,
        description: str,
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CurriculumSubjectRecord: ...
    async def update_curriculum(
        self,
        subject_id: UUID,
        *,
        code: str,
        name: str,
        semester: int,
        workload_hours: int,
        description: str,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CurriculumSubjectRecord | None: ...
    async def update_curriculum_status(
        self,
        subject_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CurriculumSubjectRecord | None: ...
    async def delete_curriculum(self, subject_id: UUID) -> bool: ...

    async def list_projects(
        self,
        *,
        status: str | None = None,
        technology: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[ProjectRecord], int]: ...
    async def get_project_by_id(
        self, project_id: UUID, *, only_published: bool = False
    ) -> ProjectRecord | None: ...
    async def create_project(
        self,
        *,
        title: str,
        summary: str,
        description: str,
        image_url: str | None,
        technologies: list[str],
        semester_label: str,
        authors: list[str],
        repository_url: str | None,
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> ProjectRecord: ...
    async def update_project(
        self,
        project_id: UUID,
        *,
        title: str,
        summary: str,
        description: str,
        image_url: str | None,
        technologies: list[str],
        semester_label: str,
        authors: list[str],
        repository_url: str | None,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> ProjectRecord | None: ...
    async def update_project_status(
        self,
        project_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> ProjectRecord | None: ...
    async def delete_project(self, project_id: UUID) -> bool: ...

    async def list_testimonials(
        self,
        *,
        status: str | None = None,
        author_role: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[TestimonialRecord], int]: ...
    async def get_testimonial_by_id(
        self, testimonial_id: UUID
    ) -> TestimonialRecord | None: ...
    async def create_testimonial(
        self,
        *,
        author_name: str,
        author_role: str,
        graduation_year: int | None,
        quote: str,
        photo_url: str | None,
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> TestimonialRecord: ...
    async def update_testimonial(
        self,
        testimonial_id: UUID,
        *,
        author_name: str,
        author_role: str,
        graduation_year: int | None,
        quote: str,
        photo_url: str | None,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> TestimonialRecord | None: ...
    async def update_testimonial_status(
        self,
        testimonial_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> TestimonialRecord | None: ...
    async def delete_testimonial(self, testimonial_id: UUID) -> bool: ...

    async def list_events(
        self,
        *,
        status: str | None = None,
        upcoming: bool = False,
        event_type: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[EventRecord], int]: ...
    async def get_event_by_id(
        self, event_id: UUID, *, only_published: bool = False
    ) -> EventRecord | None: ...
    async def create_event(
        self,
        *,
        title: str,
        description: str,
        event_type: str,
        location_name: str,
        latitude: float | None,
        longitude: float | None,
        starts_at: datetime,
        ends_at: datetime,
        qr_token: str,
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> EventRecord: ...
    async def update_event(
        self,
        event_id: UUID,
        *,
        title: str,
        description: str,
        event_type: str,
        location_name: str,
        latitude: float | None,
        longitude: float | None,
        starts_at: datetime,
        ends_at: datetime,
        qr_token: str,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> EventRecord | None: ...
    async def update_event_status(
        self,
        event_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> EventRecord | None: ...
    async def delete_event(self, event_id: UUID) -> bool: ...

    async def list_faqs(
        self, *, status: str | None = None, limit: int = 20, offset: int = 0
    ) -> tuple[list[FaqRecord], int]: ...
    async def get_faq_by_id(self, faq_id: UUID) -> FaqRecord | None: ...
    async def create_faq(
        self,
        *,
        question: str,
        answer: str,
        display_order: int,
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> FaqRecord: ...
    async def update_faq(
        self,
        faq_id: UUID,
        *,
        question: str,
        answer: str,
        display_order: int,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> FaqRecord | None: ...
    async def update_faq_status(
        self,
        faq_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> FaqRecord | None: ...
    async def delete_faq(self, faq_id: UUID) -> bool: ...

    async def list_published_quiz_questions(self) -> list[QuizQuestionRecord]: ...
    async def list_quiz_questions(
        self, *, status: str | None = None, limit: int = 20, offset: int = 0
    ) -> tuple[list[QuizQuestionRecord], int]: ...
    async def get_quiz_question_by_id(
        self, question_id: UUID
    ) -> QuizQuestionRecord | None: ...
    async def create_quiz_question(
        self,
        *,
        prompt: str,
        display_order: int,
        options: Sequence[QuizOptionInput],
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> QuizQuestionRecord: ...
    async def update_quiz_question(
        self,
        question_id: UUID,
        *,
        prompt: str,
        display_order: int,
        options: Sequence[QuizOptionInput],
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> QuizQuestionRecord | None: ...
    async def update_quiz_question_status(
        self,
        question_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> QuizQuestionRecord | None: ...
    async def delete_quiz_question(self, question_id: UUID) -> bool: ...

    async def list_contact_messages(
        self,
        *,
        is_resolved: bool | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[ContactMessageRecord], int]: ...
    async def resolve_contact_message(
        self,
        message_id: UUID,
        *,
        is_resolved: bool,
        resolved_by: UUID | None,
        resolved_at: datetime | None,
    ) -> ContactMessageRecord | None: ...


class ContentRepository:
    def __init__(self, pool: asyncpg.Pool) -> None:
        self._pool = pool

    async def _delete_by_id(self, table: str, record_id: UUID) -> bool:
        row = await self._pool.fetchrow(
            f"DELETE FROM {table} WHERE id = $1 RETURNING id",
            record_id,
        )
        return row is not None

    async def _update_status(
        self,
        table: str,
        columns: str,
        record_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> Mapping[str, Any] | None:
        return await self._pool.fetchrow(
            f"UPDATE {table} SET status = $1, approved_by = $2, approved_at = $3, "
            f"updated_at = now() WHERE id = $4 RETURNING {columns}",
            status,
            approved_by,
            approved_at,
            record_id,
        )

    async def get_latest_published_course(self) -> CourseInfoRecord | None:
        row = await self._pool.fetchrow(
            f"SELECT {_COURSE_COLUMNS} FROM course_info "
            "WHERE status = 'publicado' "
            "ORDER BY updated_at DESC, created_at DESC, id DESC LIMIT 1"
        )
        return CourseInfoRecord.from_row(row) if row is not None else None

    async def list_courses(
        self, *, status: str | None = None, limit: int = 20, offset: int = 0
    ) -> tuple[list[CourseInfoRecord], int]:
        where, params = self._build_where([("status = $", status)])
        total = int(
            await self._pool.fetchval(
                f"SELECT COUNT(*) FROM course_info{where}", *params
            )
            or 0
        )
        rows = await self._pool.fetch(
            f"SELECT {_COURSE_COLUMNS} FROM course_info{where} "
            f"ORDER BY updated_at DESC, created_at DESC, id ASC "
            f"LIMIT ${len(params) + 1} OFFSET ${len(params) + 2}",
            *params,
            limit,
            offset,
        )
        return [CourseInfoRecord.from_row(row) for row in rows], total

    async def get_course_by_id(self, course_id: UUID) -> CourseInfoRecord | None:
        row = await self._pool.fetchrow(
            f"SELECT {_COURSE_COLUMNS} FROM course_info WHERE id = $1",
            course_id,
        )
        return CourseInfoRecord.from_row(row) if row is not None else None

    async def create_course(
        self,
        *,
        slug: str,
        title: str,
        summary: str,
        graduate_profile: str,
        duration_semesters: int,
        shifts: list[str],
        admission_forms: list[str],
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CourseInfoRecord:
        try:
            row = await self._pool.fetchrow(
                "INSERT INTO course_info ("
                "slug, title, summary, graduate_profile, duration_semesters, "
                "shifts, admission_forms, status, created_by, approved_by, approved_at"
                ") VALUES ("
                "$1, $2, $3, $4, $5, $6::jsonb, $7::jsonb, $8, $9, $10, $11"
                f") RETURNING {_COURSE_COLUMNS}",
                slug,
                title,
                summary,
                graduate_profile,
                duration_semesters,
                json.dumps(shifts),
                json.dumps(admission_forms),
                status,
                created_by,
                approved_by,
                approved_at,
            )
        except asyncpg.UniqueViolationError as exc:
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe um registro de curso com este slug.",
            ) from exc
        assert row is not None
        return CourseInfoRecord.from_row(row)

    async def update_course(
        self,
        course_id: UUID,
        *,
        slug: str,
        title: str,
        summary: str,
        graduate_profile: str,
        duration_semesters: int,
        shifts: list[str],
        admission_forms: list[str],
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CourseInfoRecord | None:
        try:
            row = await self._pool.fetchrow(
                "UPDATE course_info SET "
                "slug = $1, title = $2, summary = $3, graduate_profile = $4, "
                "duration_semesters = $5, shifts = $6::jsonb, admission_forms = $7::jsonb, "
                "status = $8, approved_by = $9, approved_at = $10, updated_at = now() "
                f"WHERE id = $11 RETURNING {_COURSE_COLUMNS}",
                slug,
                title,
                summary,
                graduate_profile,
                duration_semesters,
                json.dumps(shifts),
                json.dumps(admission_forms),
                status,
                approved_by,
                approved_at,
                course_id,
            )
        except asyncpg.UniqueViolationError as exc:
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe um registro de curso com este slug.",
            ) from exc
        return CourseInfoRecord.from_row(row) if row is not None else None

    async def update_course_status(
        self,
        course_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CourseInfoRecord | None:
        row = await self._update_status(
            "course_info",
            _COURSE_COLUMNS,
            course_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return CourseInfoRecord.from_row(row) if row is not None else None

    async def delete_course(self, course_id: UUID) -> bool:
        return await self._delete_by_id("course_info", course_id)

    async def list_curriculum(
        self,
        *,
        status: str | None = None,
        semester: int | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[CurriculumSubjectRecord], int]:
        where, params = self._build_where(
            [("status = $", status), ("semester = $", semester)]
        )
        total = int(
            await self._pool.fetchval(
                f"SELECT COUNT(*) FROM curriculum_subjects{where}", *params
            )
            or 0
        )
        rows = await self._pool.fetch(
            f"SELECT {_CURRICULUM_COLUMNS} FROM curriculum_subjects{where} "
            f"ORDER BY semester ASC, code ASC, id ASC "
            f"LIMIT ${len(params) + 1} OFFSET ${len(params) + 2}",
            *params,
            limit,
            offset,
        )
        return [CurriculumSubjectRecord.from_row(row) for row in rows], total

    async def get_curriculum_by_id(
        self, subject_id: UUID
    ) -> CurriculumSubjectRecord | None:
        row = await self._pool.fetchrow(
            f"SELECT {_CURRICULUM_COLUMNS} FROM curriculum_subjects WHERE id = $1",
            subject_id,
        )
        return CurriculumSubjectRecord.from_row(row) if row is not None else None

    async def create_curriculum(
        self,
        *,
        code: str,
        name: str,
        semester: int,
        workload_hours: int,
        description: str,
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CurriculumSubjectRecord:
        try:
            row = await self._pool.fetchrow(
                "INSERT INTO curriculum_subjects ("
                "code, name, semester, workload_hours, description, status, "
                "created_by, approved_by, approved_at"
                ") VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) "
                f"RETURNING {_CURRICULUM_COLUMNS}",
                code,
                name,
                semester,
                workload_hours,
                description,
                status,
                created_by,
                approved_by,
                approved_at,
            )
        except asyncpg.UniqueViolationError as exc:
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe uma disciplina cadastrada com este código.",
            ) from exc
        assert row is not None
        return CurriculumSubjectRecord.from_row(row)

    async def update_curriculum(
        self,
        subject_id: UUID,
        *,
        code: str,
        name: str,
        semester: int,
        workload_hours: int,
        description: str,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CurriculumSubjectRecord | None:
        try:
            row = await self._pool.fetchrow(
                "UPDATE curriculum_subjects SET "
                "code = $1, name = $2, semester = $3, workload_hours = $4, "
                "description = $5, status = $6, approved_by = $7, approved_at = $8, "
                f"updated_at = now() WHERE id = $9 RETURNING {_CURRICULUM_COLUMNS}",
                code,
                name,
                semester,
                workload_hours,
                description,
                status,
                approved_by,
                approved_at,
                subject_id,
            )
        except asyncpg.UniqueViolationError as exc:
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe uma disciplina cadastrada com este código.",
            ) from exc
        return CurriculumSubjectRecord.from_row(row) if row is not None else None

    async def update_curriculum_status(
        self,
        subject_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CurriculumSubjectRecord | None:
        row = await self._update_status(
            "curriculum_subjects",
            _CURRICULUM_COLUMNS,
            subject_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return CurriculumSubjectRecord.from_row(row) if row is not None else None

    async def delete_curriculum(self, subject_id: UUID) -> bool:
        return await self._delete_by_id("curriculum_subjects", subject_id)

    async def list_projects(
        self,
        *,
        status: str | None = None,
        technology: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[ProjectRecord], int]:
        clauses: list[str] = []
        params: list[Any] = []
        if status is not None:
            params.append(status)
            clauses.append(f"status = ${len(params)}")
        if technology is not None and technology.strip():
            params.append(technology.strip())
            clauses.append(
                "EXISTS ("
                "SELECT 1 FROM jsonb_array_elements_text(technologies) AS tech "
                f"WHERE lower(tech) = lower(${len(params)})"
                ")"
            )
        where = f" WHERE {' AND '.join(clauses)}" if clauses else ""
        total = int(
            await self._pool.fetchval(f"SELECT COUNT(*) FROM projects{where}", *params)
            or 0
        )
        rows = await self._pool.fetch(
            f"SELECT {_PROJECT_COLUMNS} FROM projects{where} "
            f"ORDER BY created_at DESC, id ASC "
            f"LIMIT ${len(params) + 1} OFFSET ${len(params) + 2}",
            *params,
            limit,
            offset,
        )
        return [ProjectRecord.from_row(row) for row in rows], total

    async def get_project_by_id(
        self, project_id: UUID, *, only_published: bool = False
    ) -> ProjectRecord | None:
        filter_clause = " AND status = 'publicado'" if only_published else ""
        row = await self._pool.fetchrow(
            f"SELECT {_PROJECT_COLUMNS} FROM projects WHERE id = $1{filter_clause}",
            project_id,
        )
        return ProjectRecord.from_row(row) if row is not None else None

    async def create_project(
        self,
        *,
        title: str,
        summary: str,
        description: str,
        image_url: str | None,
        technologies: list[str],
        semester_label: str,
        authors: list[str],
        repository_url: str | None,
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> ProjectRecord:
        row = await self._pool.fetchrow(
            "INSERT INTO projects ("
            "title, summary, description, image_url, technologies, semester_label, "
            "authors, repository_url, status, created_by, approved_by, approved_at"
            ") VALUES ("
            "$1, $2, $3, $4, $5::jsonb, $6, $7::jsonb, $8, $9, $10, $11, $12"
            f") RETURNING {_PROJECT_COLUMNS}",
            title,
            summary,
            description,
            image_url,
            json.dumps(technologies),
            semester_label,
            json.dumps(authors),
            repository_url,
            status,
            created_by,
            approved_by,
            approved_at,
        )
        assert row is not None
        return ProjectRecord.from_row(row)

    async def update_project(
        self,
        project_id: UUID,
        *,
        title: str,
        summary: str,
        description: str,
        image_url: str | None,
        technologies: list[str],
        semester_label: str,
        authors: list[str],
        repository_url: str | None,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> ProjectRecord | None:
        row = await self._pool.fetchrow(
            "UPDATE projects SET "
            "title = $1, summary = $2, description = $3, image_url = $4, "
            "technologies = $5::jsonb, semester_label = $6, authors = $7::jsonb, "
            "repository_url = $8, status = $9, approved_by = $10, approved_at = $11, "
            f"updated_at = now() WHERE id = $12 RETURNING {_PROJECT_COLUMNS}",
            title,
            summary,
            description,
            image_url,
            json.dumps(technologies),
            semester_label,
            json.dumps(authors),
            repository_url,
            status,
            approved_by,
            approved_at,
            project_id,
        )
        return ProjectRecord.from_row(row) if row is not None else None

    async def update_project_status(
        self,
        project_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> ProjectRecord | None:
        row = await self._update_status(
            "projects",
            _PROJECT_COLUMNS,
            project_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return ProjectRecord.from_row(row) if row is not None else None

    async def delete_project(self, project_id: UUID) -> bool:
        return await self._delete_by_id("projects", project_id)

    async def list_testimonials(
        self,
        *,
        status: str | None = None,
        author_role: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[TestimonialRecord], int]:
        where, params = self._build_where(
            [("status = $", status), ("author_role = $", author_role)]
        )
        total = int(
            await self._pool.fetchval(
                f"SELECT COUNT(*) FROM testimonials{where}", *params
            )
            or 0
        )
        rows = await self._pool.fetch(
            f"SELECT {_TESTIMONIAL_COLUMNS} FROM testimonials{where} "
            f"ORDER BY created_at DESC, id ASC "
            f"LIMIT ${len(params) + 1} OFFSET ${len(params) + 2}",
            *params,
            limit,
            offset,
        )
        return [TestimonialRecord.from_row(row) for row in rows], total

    async def get_testimonial_by_id(
        self, testimonial_id: UUID
    ) -> TestimonialRecord | None:
        row = await self._pool.fetchrow(
            f"SELECT {_TESTIMONIAL_COLUMNS} FROM testimonials WHERE id = $1",
            testimonial_id,
        )
        return TestimonialRecord.from_row(row) if row is not None else None

    async def create_testimonial(
        self,
        *,
        author_name: str,
        author_role: str,
        graduation_year: int | None,
        quote: str,
        photo_url: str | None,
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> TestimonialRecord:
        row = await self._pool.fetchrow(
            "INSERT INTO testimonials ("
            "author_name, author_role, graduation_year, quote, photo_url, status, "
            "created_by, approved_by, approved_at"
            ") VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) "
            f"RETURNING {_TESTIMONIAL_COLUMNS}",
            author_name,
            author_role,
            graduation_year,
            quote,
            photo_url,
            status,
            created_by,
            approved_by,
            approved_at,
        )
        assert row is not None
        return TestimonialRecord.from_row(row)

    async def update_testimonial(
        self,
        testimonial_id: UUID,
        *,
        author_name: str,
        author_role: str,
        graduation_year: int | None,
        quote: str,
        photo_url: str | None,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> TestimonialRecord | None:
        row = await self._pool.fetchrow(
            "UPDATE testimonials SET "
            "author_name = $1, author_role = $2, graduation_year = $3, quote = $4, "
            "photo_url = $5, status = $6, approved_by = $7, approved_at = $8, "
            f"updated_at = now() WHERE id = $9 RETURNING {_TESTIMONIAL_COLUMNS}",
            author_name,
            author_role,
            graduation_year,
            quote,
            photo_url,
            status,
            approved_by,
            approved_at,
            testimonial_id,
        )
        return TestimonialRecord.from_row(row) if row is not None else None

    async def update_testimonial_status(
        self,
        testimonial_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> TestimonialRecord | None:
        row = await self._update_status(
            "testimonials",
            _TESTIMONIAL_COLUMNS,
            testimonial_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return TestimonialRecord.from_row(row) if row is not None else None

    async def delete_testimonial(self, testimonial_id: UUID) -> bool:
        return await self._delete_by_id("testimonials", testimonial_id)

    async def list_events(
        self,
        *,
        status: str | None = None,
        upcoming: bool = False,
        event_type: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[EventRecord], int]:
        clauses: list[str] = []
        params: list[Any] = []
        if status is not None:
            params.append(status)
            clauses.append(f"status = ${len(params)}")
        if upcoming:
            clauses.append("ends_at >= now()")
        if event_type is not None:
            params.append(event_type)
            clauses.append(f"event_type = ${len(params)}")
        where = f" WHERE {' AND '.join(clauses)}" if clauses else ""
        total = int(
            await self._pool.fetchval(f"SELECT COUNT(*) FROM events{where}", *params)
            or 0
        )
        rows = await self._pool.fetch(
            f"SELECT {_EVENT_COLUMNS} FROM events{where} "
            f"ORDER BY starts_at ASC, id ASC "
            f"LIMIT ${len(params) + 1} OFFSET ${len(params) + 2}",
            *params,
            limit,
            offset,
        )
        return [EventRecord.from_row(row) for row in rows], total

    async def get_event_by_id(
        self, event_id: UUID, *, only_published: bool = False
    ) -> EventRecord | None:
        filter_clause = " AND status = 'publicado'" if only_published else ""
        row = await self._pool.fetchrow(
            f"SELECT {_EVENT_COLUMNS} FROM events WHERE id = $1{filter_clause}",
            event_id,
        )
        return EventRecord.from_row(row) if row is not None else None

    async def create_event(
        self,
        *,
        title: str,
        description: str,
        event_type: str,
        location_name: str,
        latitude: float | None,
        longitude: float | None,
        starts_at: datetime,
        ends_at: datetime,
        qr_token: str,
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> EventRecord:
        try:
            row = await self._pool.fetchrow(
                "INSERT INTO events ("
                "title, description, event_type, location_name, latitude, longitude, "
                "starts_at, ends_at, qr_token, status, created_by, approved_by, approved_at"
                ") VALUES ("
                "$1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13"
                f") RETURNING {_EVENT_COLUMNS}",
                title,
                description,
                event_type,
                location_name,
                latitude,
                longitude,
                starts_at,
                ends_at,
                qr_token,
                status,
                created_by,
                approved_by,
                approved_at,
            )
        except asyncpg.UniqueViolationError as exc:
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe um evento cadastrado com este qr_token.",
            ) from exc
        assert row is not None
        return EventRecord.from_row(row)

    async def update_event(
        self,
        event_id: UUID,
        *,
        title: str,
        description: str,
        event_type: str,
        location_name: str,
        latitude: float | None,
        longitude: float | None,
        starts_at: datetime,
        ends_at: datetime,
        qr_token: str,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> EventRecord | None:
        try:
            row = await self._pool.fetchrow(
                "UPDATE events SET "
                "title = $1, description = $2, event_type = $3, location_name = $4, "
                "latitude = $5, longitude = $6, starts_at = $7, ends_at = $8, "
                "qr_token = $9, status = $10, approved_by = $11, approved_at = $12, "
                f"updated_at = now() WHERE id = $13 RETURNING {_EVENT_COLUMNS}",
                title,
                description,
                event_type,
                location_name,
                latitude,
                longitude,
                starts_at,
                ends_at,
                qr_token,
                status,
                approved_by,
                approved_at,
                event_id,
            )
        except asyncpg.UniqueViolationError as exc:
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe um evento cadastrado com este qr_token.",
            ) from exc
        return EventRecord.from_row(row) if row is not None else None

    async def update_event_status(
        self,
        event_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> EventRecord | None:
        row = await self._update_status(
            "events",
            _EVENT_COLUMNS,
            event_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return EventRecord.from_row(row) if row is not None else None

    async def delete_event(self, event_id: UUID) -> bool:
        return await self._delete_by_id("events", event_id)

    async def list_faqs(
        self, *, status: str | None = None, limit: int = 20, offset: int = 0
    ) -> tuple[list[FaqRecord], int]:
        where, params = self._build_where([("status = $", status)])
        total = int(
            await self._pool.fetchval(f"SELECT COUNT(*) FROM faqs{where}", *params) or 0
        )
        rows = await self._pool.fetch(
            f"SELECT {_FAQ_COLUMNS} FROM faqs{where} "
            f"ORDER BY display_order ASC, created_at ASC, id ASC "
            f"LIMIT ${len(params) + 1} OFFSET ${len(params) + 2}",
            *params,
            limit,
            offset,
        )
        return [FaqRecord.from_row(row) for row in rows], total

    async def get_faq_by_id(self, faq_id: UUID) -> FaqRecord | None:
        row = await self._pool.fetchrow(
            f"SELECT {_FAQ_COLUMNS} FROM faqs WHERE id = $1",
            faq_id,
        )
        return FaqRecord.from_row(row) if row is not None else None

    async def create_faq(
        self,
        *,
        question: str,
        answer: str,
        display_order: int,
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> FaqRecord:
        row = await self._pool.fetchrow(
            "INSERT INTO faqs ("
            "question, answer, display_order, status, created_by, approved_by, approved_at"
            ") VALUES ($1, $2, $3, $4, $5, $6, $7) "
            f"RETURNING {_FAQ_COLUMNS}",
            question,
            answer,
            display_order,
            status,
            created_by,
            approved_by,
            approved_at,
        )
        assert row is not None
        return FaqRecord.from_row(row)

    async def update_faq(
        self,
        faq_id: UUID,
        *,
        question: str,
        answer: str,
        display_order: int,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> FaqRecord | None:
        row = await self._pool.fetchrow(
            "UPDATE faqs SET "
            "question = $1, answer = $2, display_order = $3, status = $4, "
            "approved_by = $5, approved_at = $6, updated_at = now() "
            f"WHERE id = $7 RETURNING {_FAQ_COLUMNS}",
            question,
            answer,
            display_order,
            status,
            approved_by,
            approved_at,
            faq_id,
        )
        return FaqRecord.from_row(row) if row is not None else None

    async def update_faq_status(
        self,
        faq_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> FaqRecord | None:
        row = await self._update_status(
            "faqs",
            _FAQ_COLUMNS,
            faq_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        return FaqRecord.from_row(row) if row is not None else None

    async def delete_faq(self, faq_id: UUID) -> bool:
        return await self._delete_by_id("faqs", faq_id)

    async def _fetch_options_by_question_ids(
        self, question_ids: list[UUID]
    ) -> dict[UUID, list[QuizOptionRecord]]:
        if not question_ids:
            return {}
        option_rows = await self._pool.fetch(
            f"SELECT {_QUIZ_OPTION_COLUMNS} FROM quiz_options "
            "WHERE question_id = ANY($1::uuid[]) "
            "ORDER BY display_order ASC, id ASC",
            question_ids,
        )
        grouped: dict[UUID, list[QuizOptionRecord]] = {qid: [] for qid in question_ids}
        for row in option_rows:
            opt = QuizOptionRecord.from_row(row)
            grouped.setdefault(opt.question_id, []).append(opt)
        return grouped

    async def list_published_quiz_questions(self) -> list[QuizQuestionRecord]:
        rows = await self._pool.fetch(
            f"SELECT {_QUIZ_QUESTION_COLUMNS} FROM quiz_questions "
            "WHERE status = 'publicado' "
            "ORDER BY display_order ASC, created_at ASC, id ASC"
        )
        qids = [row["id"] for row in rows]
        options_map = await self._fetch_options_by_question_ids(qids)
        return [
            QuizQuestionRecord.from_row(row, options_map.get(row["id"], []))
            for row in rows
        ]

    async def list_quiz_questions(
        self, *, status: str | None = None, limit: int = 20, offset: int = 0
    ) -> tuple[list[QuizQuestionRecord], int]:
        where, params = self._build_where([("status = $", status)])
        total = int(
            await self._pool.fetchval(
                f"SELECT COUNT(*) FROM quiz_questions{where}", *params
            )
            or 0
        )
        rows = await self._pool.fetch(
            f"SELECT {_QUIZ_QUESTION_COLUMNS} FROM quiz_questions{where} "
            f"ORDER BY display_order ASC, created_at ASC, id ASC "
            f"LIMIT ${len(params) + 1} OFFSET ${len(params) + 2}",
            *params,
            limit,
            offset,
        )
        qids = [row["id"] for row in rows]
        options_map = await self._fetch_options_by_question_ids(qids)
        records = [
            QuizQuestionRecord.from_row(row, options_map.get(row["id"], []))
            for row in rows
        ]
        return records, total

    async def get_quiz_question_by_id(
        self, question_id: UUID
    ) -> QuizQuestionRecord | None:
        row = await self._pool.fetchrow(
            f"SELECT {_QUIZ_QUESTION_COLUMNS} FROM quiz_questions WHERE id = $1",
            question_id,
        )
        if row is None:
            return None
        options_map = await self._fetch_options_by_question_ids([row["id"]])
        return QuizQuestionRecord.from_row(row, options_map.get(row["id"], []))

    async def create_quiz_question(
        self,
        *,
        prompt: str,
        display_order: int,
        options: Sequence[QuizOptionInput],
        status: str,
        created_by: UUID | None,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> QuizQuestionRecord:
        async with self._pool.acquire() as conn, conn.transaction():
            q_row = await conn.fetchrow(
                "INSERT INTO quiz_questions ("
                "prompt, display_order, status, created_by, approved_by, approved_at"
                ") VALUES ($1, $2, $3, $4, $5, $6) "
                f"RETURNING {_QUIZ_QUESTION_COLUMNS}",
                prompt,
                display_order,
                status,
                created_by,
                approved_by,
                approved_at,
            )
            assert q_row is not None
            question_id = q_row["id"]
            option_records: list[QuizOptionRecord] = []
            for option in options:
                opt_row = await conn.fetchrow(
                    "INSERT INTO quiz_options ("
                    "question_id, label, display_order, weight_frontend_mobile, "
                    "weight_backend_dados, weight_infra_iot, weight_fullstack"
                    ") VALUES ($1, $2, $3, $4, $5, $6, $7) "
                    f"RETURNING {_QUIZ_OPTION_COLUMNS}",
                    question_id,
                    option.label,
                    option.display_order,
                    option.weight_frontend_mobile,
                    option.weight_backend_dados,
                    option.weight_infra_iot,
                    option.weight_fullstack,
                )
                assert opt_row is not None
                option_records.append(QuizOptionRecord.from_row(opt_row))
            option_records.sort(key=lambda o: (o.display_order, str(o.id)))
            return QuizQuestionRecord.from_row(q_row, option_records)

    async def update_quiz_question(
        self,
        question_id: UUID,
        *,
        prompt: str,
        display_order: int,
        options: Sequence[QuizOptionInput],
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> QuizQuestionRecord | None:
        async with self._pool.acquire() as conn, conn.transaction():
            q_row = await conn.fetchrow(
                "UPDATE quiz_questions SET "
                "prompt = $1, display_order = $2, status = $3, "
                "approved_by = $4, approved_at = $5, updated_at = now() "
                f"WHERE id = $6 RETURNING {_QUIZ_QUESTION_COLUMNS}",
                prompt,
                display_order,
                status,
                approved_by,
                approved_at,
                question_id,
            )
            if q_row is None:
                return None
            await conn.execute(
                "DELETE FROM quiz_options WHERE question_id = $1",
                question_id,
            )
            option_records: list[QuizOptionRecord] = []
            for option in options:
                opt_row = await conn.fetchrow(
                    "INSERT INTO quiz_options ("
                    "question_id, label, display_order, weight_frontend_mobile, "
                    "weight_backend_dados, weight_infra_iot, weight_fullstack"
                    ") VALUES ($1, $2, $3, $4, $5, $6, $7) "
                    f"RETURNING {_QUIZ_OPTION_COLUMNS}",
                    question_id,
                    option.label,
                    option.display_order,
                    option.weight_frontend_mobile,
                    option.weight_backend_dados,
                    option.weight_infra_iot,
                    option.weight_fullstack,
                )
                assert opt_row is not None
                option_records.append(QuizOptionRecord.from_row(opt_row))
            option_records.sort(key=lambda o: (o.display_order, str(o.id)))
            return QuizQuestionRecord.from_row(q_row, option_records)

    async def update_quiz_question_status(
        self,
        question_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> QuizQuestionRecord | None:
        row = await self._update_status(
            "quiz_questions",
            _QUIZ_QUESTION_COLUMNS,
            question_id,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
        )
        if row is None:
            return None
        options_map = await self._fetch_options_by_question_ids([row["id"]])
        return QuizQuestionRecord.from_row(row, options_map.get(row["id"], []))

    async def delete_quiz_question(self, question_id: UUID) -> bool:
        return await self._delete_by_id("quiz_questions", question_id)

    async def list_contact_messages(
        self,
        *,
        is_resolved: bool | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[ContactMessageRecord], int]:
        where, params = self._build_where([("is_resolved = $", is_resolved)])
        total = int(
            await self._pool.fetchval(
                f"SELECT COUNT(*) FROM contact_messages{where}", *params
            )
            or 0
        )
        rows = await self._pool.fetch(
            f"SELECT {_CONTACT_MESSAGE_COLUMNS} FROM contact_messages{where} "
            f"ORDER BY created_at DESC, id ASC "
            f"LIMIT ${len(params) + 1} OFFSET ${len(params) + 2}",
            *params,
            limit,
            offset,
        )
        return [ContactMessageRecord.from_row(row) for row in rows], total

    async def resolve_contact_message(
        self,
        message_id: UUID,
        *,
        is_resolved: bool,
        resolved_by: UUID | None,
        resolved_at: datetime | None,
    ) -> ContactMessageRecord | None:
        row = await self._pool.fetchrow(
            "UPDATE contact_messages SET "
            "is_resolved = $1, resolved_by = $2, resolved_at = $3 "
            f"WHERE id = $4 RETURNING {_CONTACT_MESSAGE_COLUMNS}",
            is_resolved,
            resolved_by,
            resolved_at,
            message_id,
        )
        return ContactMessageRecord.from_row(row) if row is not None else None

    @staticmethod
    def _build_where(filters: list[tuple[str, Any]]) -> tuple[str, list[Any]]:
        clauses: list[str] = []
        params: list[Any] = []
        for prefix, value in filters:
            if value is not None:
                params.append(value)
                clauses.append(f"{prefix}{len(params)}")
        where = f" WHERE {' AND '.join(clauses)}" if clauses else ""
        return where, params
