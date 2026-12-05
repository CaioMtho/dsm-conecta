from __future__ import annotations

from collections.abc import Sequence
from dataclasses import replace
from datetime import UTC, datetime
from uuid import UUID, uuid4

from gateway.errors import AppError
from gateway.repositories.content_repo import (
    ContactMessageRecord,
    CourseInfoRecord,
    CurriculumSubjectRecord,
    EventRecord,
    FaqRecord,
    ProjectRecord,
    QuizOptionRecord,
    QuizQuestionRecord,
    TestimonialRecord,
)
from gateway.schemas.content import QuizOptionInput


class InMemoryContentRepository:
    def __init__(self) -> None:
        self.courses: dict[UUID, CourseInfoRecord] = {}
        self.curriculum: dict[UUID, CurriculumSubjectRecord] = {}
        self.projects: dict[UUID, ProjectRecord] = {}
        self.testimonials: dict[UUID, TestimonialRecord] = {}
        self.events: dict[UUID, EventRecord] = {}
        self.faqs: dict[UUID, FaqRecord] = {}
        self.quiz_questions: dict[UUID, QuizQuestionRecord] = {}
        self.contact_messages: dict[UUID, ContactMessageRecord] = {}

    async def get_latest_published_course(self) -> CourseInfoRecord | None:
        published = [c for c in self.courses.values() if c.status == "publicado"]
        if not published:
            return None
        published.sort(
            key=lambda c: (c.updated_at, c.created_at, str(c.id)),
            reverse=True,
        )
        return published[0]

    async def list_courses(
        self, *, status: str | None = None, limit: int = 20, offset: int = 0
    ) -> tuple[list[CourseInfoRecord], int]:
        items = list(self.courses.values())
        if status is not None:
            items = [c for c in items if c.status == status]
        items.sort(key=lambda c: (c.updated_at, c.created_at), reverse=True)
        return items[offset : offset + limit], len(items)

    async def get_course_by_id(self, course_id: UUID) -> CourseInfoRecord | None:
        return self.courses.get(course_id)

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
        if any(c.slug == slug for c in self.courses.values()):
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe um registro de curso com este slug.",
            )
        now = datetime.now(UTC)
        rec = CourseInfoRecord(
            id=uuid4(),
            slug=slug,
            title=title,
            summary=summary,
            graduate_profile=graduate_profile,
            duration_semesters=duration_semesters,
            shifts=list(shifts),
            admission_forms=list(admission_forms),
            status=status,
            created_by=created_by,
            approved_by=approved_by,
            approved_at=approved_at,
            created_at=now,
            updated_at=now,
        )
        self.courses[rec.id] = rec
        return rec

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
        existing = self.courses.get(course_id)
        if existing is None:
            return None
        if any(c.slug == slug and c.id != course_id for c in self.courses.values()):
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe um registro de curso com este slug.",
            )
        updated = replace(
            existing,
            slug=slug,
            title=title,
            summary=summary,
            graduate_profile=graduate_profile,
            duration_semesters=duration_semesters,
            shifts=list(shifts),
            admission_forms=list(admission_forms),
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.courses[course_id] = updated
        return updated

    async def update_course_status(
        self,
        course_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CourseInfoRecord | None:
        existing = self.courses.get(course_id)
        if existing is None:
            return None
        updated = replace(
            existing,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.courses[course_id] = updated
        return updated

    async def delete_course(self, course_id: UUID) -> bool:
        return self.courses.pop(course_id, None) is not None

    async def list_curriculum(
        self,
        *,
        status: str | None = None,
        semester: int | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[CurriculumSubjectRecord], int]:
        items = list(self.curriculum.values())
        if status is not None:
            items = [s for s in items if s.status == status]
        if semester is not None:
            items = [s for s in items if s.semester == semester]
        items.sort(key=lambda s: (s.semester, s.code, str(s.id)))
        return items[offset : offset + limit], len(items)

    async def get_curriculum_by_id(
        self, subject_id: UUID
    ) -> CurriculumSubjectRecord | None:
        return self.curriculum.get(subject_id)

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
        if any(s.code == code for s in self.curriculum.values()):
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe uma disciplina cadastrada com este código.",
            )
        now = datetime.now(UTC)
        rec = CurriculumSubjectRecord(
            id=uuid4(),
            code=code,
            name=name,
            semester=semester,
            workload_hours=workload_hours,
            description=description,
            status=status,
            created_by=created_by,
            approved_by=approved_by,
            approved_at=approved_at,
            created_at=now,
            updated_at=now,
        )
        self.curriculum[rec.id] = rec
        return rec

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
        existing = self.curriculum.get(subject_id)
        if existing is None:
            return None
        if any(
            s.code == code and s.id != subject_id for s in self.curriculum.values()
        ):
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe uma disciplina cadastrada com este código.",
            )
        updated = replace(
            existing,
            code=code,
            name=name,
            semester=semester,
            workload_hours=workload_hours,
            description=description,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.curriculum[subject_id] = updated
        return updated

    async def update_curriculum_status(
        self,
        subject_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> CurriculumSubjectRecord | None:
        existing = self.curriculum.get(subject_id)
        if existing is None:
            return None
        updated = replace(
            existing,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.curriculum[subject_id] = updated
        return updated

    async def delete_curriculum(self, subject_id: UUID) -> bool:
        return self.curriculum.pop(subject_id, None) is not None

    async def list_projects(
        self,
        *,
        status: str | None = None,
        technology: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[ProjectRecord], int]:
        items = list(self.projects.values())
        if status is not None:
            items = [p for p in items if p.status == status]
        if technology is not None and technology.strip():
            needle = technology.strip().lower()
            items = [
                p for p in items if any(t.lower() == needle for t in p.technologies)
            ]
        items.sort(key=lambda p: p.created_at, reverse=True)
        return items[offset : offset + limit], len(items)

    async def get_project_by_id(
        self, project_id: UUID, *, only_published: bool = False
    ) -> ProjectRecord | None:
        rec = self.projects.get(project_id)
        if rec is None:
            return None
        if only_published and rec.status != "publicado":
            return None
        return rec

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
        now = datetime.now(UTC)
        rec = ProjectRecord(
            id=uuid4(),
            title=title,
            summary=summary,
            description=description,
            image_url=image_url,
            technologies=list(technologies),
            semester_label=semester_label,
            authors=list(authors),
            repository_url=repository_url,
            status=status,
            created_by=created_by,
            approved_by=approved_by,
            approved_at=approved_at,
            created_at=now,
            updated_at=now,
        )
        self.projects[rec.id] = rec
        return rec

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
        existing = self.projects.get(project_id)
        if existing is None:
            return None
        updated = replace(
            existing,
            title=title,
            summary=summary,
            description=description,
            image_url=image_url,
            technologies=list(technologies),
            semester_label=semester_label,
            authors=list(authors),
            repository_url=repository_url,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.projects[project_id] = updated
        return updated

    async def update_project_status(
        self,
        project_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> ProjectRecord | None:
        existing = self.projects.get(project_id)
        if existing is None:
            return None
        updated = replace(
            existing,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.projects[project_id] = updated
        return updated

    async def delete_project(self, project_id: UUID) -> bool:
        return self.projects.pop(project_id, None) is not None

    async def list_testimonials(
        self,
        *,
        status: str | None = None,
        author_role: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[TestimonialRecord], int]:
        items = list(self.testimonials.values())
        if status is not None:
            items = [t for t in items if t.status == status]
        if author_role is not None:
            items = [t for t in items if t.author_role == author_role]
        items.sort(key=lambda t: t.created_at, reverse=True)
        return items[offset : offset + limit], len(items)

    async def get_testimonial_by_id(
        self, testimonial_id: UUID
    ) -> TestimonialRecord | None:
        return self.testimonials.get(testimonial_id)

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
        now = datetime.now(UTC)
        rec = TestimonialRecord(
            id=uuid4(),
            author_name=author_name,
            author_role=author_role,
            graduation_year=graduation_year,
            quote=quote,
            photo_url=photo_url,
            status=status,
            created_by=created_by,
            approved_by=approved_by,
            approved_at=approved_at,
            created_at=now,
            updated_at=now,
        )
        self.testimonials[rec.id] = rec
        return rec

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
        existing = self.testimonials.get(testimonial_id)
        if existing is None:
            return None
        updated = replace(
            existing,
            author_name=author_name,
            author_role=author_role,
            graduation_year=graduation_year,
            quote=quote,
            photo_url=photo_url,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.testimonials[testimonial_id] = updated
        return updated

    async def update_testimonial_status(
        self,
        testimonial_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> TestimonialRecord | None:
        existing = self.testimonials.get(testimonial_id)
        if existing is None:
            return None
        updated = replace(
            existing,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.testimonials[testimonial_id] = updated
        return updated

    async def delete_testimonial(self, testimonial_id: UUID) -> bool:
        return self.testimonials.pop(testimonial_id, None) is not None

    async def list_events(
        self,
        *,
        status: str | None = None,
        upcoming: bool = False,
        event_type: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[EventRecord], int]:
        items = list(self.events.values())
        now = datetime.now(UTC)
        if status is not None:
            items = [e for e in items if e.status == status]
        if upcoming:
            items = [e for e in items if e.ends_at >= now]
        if event_type is not None:
            items = [e for e in items if e.event_type == event_type]
        items.sort(key=lambda e: (e.starts_at, str(e.id)))
        return items[offset : offset + limit], len(items)

    async def get_event_by_id(
        self, event_id: UUID, *, only_published: bool = False
    ) -> EventRecord | None:
        rec = self.events.get(event_id)
        if rec is None:
            return None
        if only_published and rec.status != "publicado":
            return None
        return rec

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
        if any(e.qr_token == qr_token for e in self.events.values()):
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe um evento cadastrado com este qr_token.",
            )
        now = datetime.now(UTC)
        rec = EventRecord(
            id=uuid4(),
            title=title,
            description=description,
            event_type=event_type,
            location_name=location_name,
            latitude=latitude,
            longitude=longitude,
            starts_at=starts_at,
            ends_at=ends_at,
            qr_token=qr_token,
            status=status,
            created_by=created_by,
            approved_by=approved_by,
            approved_at=approved_at,
            created_at=now,
            updated_at=now,
        )
        self.events[rec.id] = rec
        return rec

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
        existing = self.events.get(event_id)
        if existing is None:
            return None
        if any(
            e.qr_token == qr_token and e.id != event_id for e in self.events.values()
        ):
            raise AppError(
                status_code=409,
                code="conflict",
                message="Já existe um evento cadastrado com este qr_token.",
            )
        updated = replace(
            existing,
            title=title,
            description=description,
            event_type=event_type,
            location_name=location_name,
            latitude=latitude,
            longitude=longitude,
            starts_at=starts_at,
            ends_at=ends_at,
            qr_token=qr_token,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.events[event_id] = updated
        return updated

    async def update_event_status(
        self,
        event_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> EventRecord | None:
        existing = self.events.get(event_id)
        if existing is None:
            return None
        updated = replace(
            existing,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.events[event_id] = updated
        return updated

    async def delete_event(self, event_id: UUID) -> bool:
        return self.events.pop(event_id, None) is not None

    async def list_faqs(
        self, *, status: str | None = None, limit: int = 20, offset: int = 0
    ) -> tuple[list[FaqRecord], int]:
        items = list(self.faqs.values())
        if status is not None:
            items = [f for f in items if f.status == status]
        items.sort(key=lambda f: (f.display_order, f.created_at, str(f.id)))
        return items[offset : offset + limit], len(items)

    async def get_faq_by_id(self, faq_id: UUID) -> FaqRecord | None:
        return self.faqs.get(faq_id)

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
        now = datetime.now(UTC)
        rec = FaqRecord(
            id=uuid4(),
            question=question,
            answer=answer,
            display_order=display_order,
            status=status,
            created_by=created_by,
            approved_by=approved_by,
            approved_at=approved_at,
            created_at=now,
            updated_at=now,
        )
        self.faqs[rec.id] = rec
        return rec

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
        existing = self.faqs.get(faq_id)
        if existing is None:
            return None
        updated = replace(
            existing,
            question=question,
            answer=answer,
            display_order=display_order,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.faqs[faq_id] = updated
        return updated

    async def update_faq_status(
        self,
        faq_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> FaqRecord | None:
        existing = self.faqs.get(faq_id)
        if existing is None:
            return None
        updated = replace(
            existing,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.faqs[faq_id] = updated
        return updated

    async def delete_faq(self, faq_id: UUID) -> bool:
        return self.faqs.pop(faq_id, None) is not None

    async def list_published_quiz_questions(self) -> list[QuizQuestionRecord]:
        items = [q for q in self.quiz_questions.values() if q.status == "publicado"]
        items.sort(key=lambda q: (q.display_order, q.created_at, str(q.id)))
        return items

    async def list_quiz_questions(
        self, *, status: str | None = None, limit: int = 20, offset: int = 0
    ) -> tuple[list[QuizQuestionRecord], int]:
        items = list(self.quiz_questions.values())
        if status is not None:
            items = [q for q in items if q.status == status]
        items.sort(key=lambda q: (q.display_order, q.created_at, str(q.id)))
        return items[offset : offset + limit], len(items)

    async def get_quiz_question_by_id(
        self, question_id: UUID
    ) -> QuizQuestionRecord | None:
        return self.quiz_questions.get(question_id)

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
        now = datetime.now(UTC)
        qid = uuid4()
        opt_records = sorted(
            [
                QuizOptionRecord(
                    id=uuid4(),
                    question_id=qid,
                    label=opt.label,
                    display_order=opt.display_order,
                    weight_frontend_mobile=opt.weight_frontend_mobile,
                    weight_backend_dados=opt.weight_backend_dados,
                    weight_infra_iot=opt.weight_infra_iot,
                    weight_fullstack=opt.weight_fullstack,
                )
                for opt in options
            ],
            key=lambda o: (o.display_order, str(o.id)),
        )
        rec = QuizQuestionRecord(
            id=qid,
            prompt=prompt,
            display_order=display_order,
            status=status,
            created_by=created_by,
            approved_by=approved_by,
            approved_at=approved_at,
            created_at=now,
            updated_at=now,
            options=opt_records,
        )
        self.quiz_questions[qid] = rec
        return rec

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
        existing = self.quiz_questions.get(question_id)
        if existing is None:
            return None
        opt_records = sorted(
            [
                QuizOptionRecord(
                    id=uuid4(),
                    question_id=question_id,
                    label=opt.label,
                    display_order=opt.display_order,
                    weight_frontend_mobile=opt.weight_frontend_mobile,
                    weight_backend_dados=opt.weight_backend_dados,
                    weight_infra_iot=opt.weight_infra_iot,
                    weight_fullstack=opt.weight_fullstack,
                )
                for opt in options
            ],
            key=lambda o: (o.display_order, str(o.id)),
        )
        updated = replace(
            existing,
            prompt=prompt,
            display_order=display_order,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
            options=opt_records,
        )
        self.quiz_questions[question_id] = updated
        return updated

    async def update_quiz_question_status(
        self,
        question_id: UUID,
        *,
        status: str,
        approved_by: UUID | None,
        approved_at: datetime | None,
    ) -> QuizQuestionRecord | None:
        existing = self.quiz_questions.get(question_id)
        if existing is None:
            return None
        updated = replace(
            existing,
            status=status,
            approved_by=approved_by,
            approved_at=approved_at,
            updated_at=datetime.now(UTC),
        )
        self.quiz_questions[question_id] = updated
        return updated

    async def delete_quiz_question(self, question_id: UUID) -> bool:
        return self.quiz_questions.pop(question_id, None) is not None

    def seed_contact_message(
        self,
        *,
        subject: str,
        message: str,
        sender_name: str | None = "Visitante",
        sender_email: str | None = "visitante@example.com",
        is_resolved: bool = False,
        session_id: UUID | None = None,
    ) -> ContactMessageRecord:
        rec = ContactMessageRecord(
            id=uuid4(),
            session_id=session_id,
            sender_name=sender_name,
            sender_email=sender_email,
            subject=subject,
            message=message,
            is_resolved=is_resolved,
            resolved_by=None,
            resolved_at=None,
            created_at=datetime.now(UTC),
        )
        self.contact_messages[rec.id] = rec
        return rec

    async def list_contact_messages(
        self,
        *,
        is_resolved: bool | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> tuple[list[ContactMessageRecord], int]:
        items = list(self.contact_messages.values())
        if is_resolved is not None:
            items = [m for m in items if m.is_resolved is is_resolved]
        items.sort(key=lambda m: (m.created_at, str(m.id)), reverse=True)
        return items[offset : offset + limit], len(items)

    async def resolve_contact_message(
        self,
        message_id: UUID,
        *,
        is_resolved: bool,
        resolved_by: UUID | None,
        resolved_at: datetime | None,
    ) -> ContactMessageRecord | None:
        existing = self.contact_messages.get(message_id)
        if existing is None:
            return None
        updated = replace(
            existing,
            is_resolved=is_resolved,
            resolved_by=resolved_by,
            resolved_at=resolved_at,
        )
        self.contact_messages[message_id] = updated
        return updated
