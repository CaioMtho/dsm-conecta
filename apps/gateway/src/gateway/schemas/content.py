from __future__ import annotations

from datetime import UTC, datetime
from typing import ClassVar, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

ContentStatus = Literal["rascunho", "pendente_aprovacao", "publicado", "arquivado"]
AuthorRole = Literal["estudante", "egresso"]
EventType = Literal["divulgacao", "vestibular", "palestra", "feira", "outro"]

_INT32_MIN = -2_147_483_648
_INT32_MAX = 2_147_483_647
_SMALLINT_MAX = 32_767


def _strip_str(value: object) -> object:
    if isinstance(value, str):
        return value.strip()
    return value


def _strip_optional_str(value: object) -> object:
    if isinstance(value, str):
        stripped = value.strip()
        return stripped if stripped else None
    return value


def _strip_str_list(value: list[str]) -> list[str]:
    return [item.strip() for item in value if item.strip()]


def _ensure_utc(value: datetime) -> datetime:
    if value.tzinfo is None:
        return value.replace(tzinfo=UTC)
    return value


class StatusUpdateRequest(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={"example": {"status": "publicado"}},
    )

    status: ContentStatus


class _AdminAuditFields(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    status: ContentStatus
    created_by: UUID | None = None
    approved_by: UUID | None = None
    approved_at: datetime | None = None
    created_at: datetime
    updated_at: datetime


class _CourseInfoBase(BaseModel):
    slug: str = Field(min_length=1, max_length=64)
    title: str = Field(min_length=1, max_length=180)
    summary: str = Field(min_length=1)
    graduate_profile: str = Field(min_length=1)
    duration_semesters: int = Field(ge=1, le=12)
    shifts: list[str] = Field(default_factory=list)
    admission_forms: list[str] = Field(default_factory=list)

    @field_validator("slug", "title", "summary", "graduate_profile", mode="before")
    @classmethod
    def _strip_text_fields(cls, value: object) -> object:
        return _strip_str(value)

    @field_validator("shifts", "admission_forms", mode="after")
    @classmethod
    def _normalize_string_lists(cls, value: list[str]) -> list[str]:
        return _strip_str_list(value)


class CourseInfoCreate(_CourseInfoBase):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "slug": "dsm-fatec-franca",
                "title": "Desenvolvimento de Software Multiplataforma",
                "summary": "Curso superior de tecnologia focado em software web, mobile e nuvem.",
                "graduate_profile": "Profissional apto a projetar e desenvolver sistemas multiplataforma.",
                "duration_semesters": 6,
                "shifts": ["Noturno"],
                "admission_forms": ["Vestibular Fatec", "Provão Paulista"],
                "status": "pendente_aprovacao",
            }
        }
    )

    status: ContentStatus = "pendente_aprovacao"


class CourseInfoUpdate(_CourseInfoBase):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "slug": "dsm-fatec-franca",
                "title": "Desenvolvimento de Software Multiplataforma",
                "summary": "Resumo atualizado do curso DSM.",
                "graduate_profile": "Perfil atualizado do egresso.",
                "duration_semesters": 6,
                "shifts": ["Matutino", "Noturno"],
                "admission_forms": ["Vestibular Fatec"],
            }
        }
    )


class CourseInfoPublicOut(BaseModel):
    model_config = ConfigDict(
        from_attributes=True,
        json_schema_extra={
            "example": {
                "id": "550e8400-e29b-41d4-a716-446655440001",
                "slug": "dsm-fatec-franca",
                "title": "Desenvolvimento de Software Multiplataforma",
                "summary": "Curso superior de tecnologia focado em software multiplataforma.",
                "graduate_profile": "Profissional full-stack preparado para o mercado.",
                "duration_semesters": 6,
                "shifts": ["Noturno"],
                "admission_forms": ["Vestibular Fatec"],
                "created_at": "2026-11-22T20:00:00Z",
                "updated_at": "2026-11-22T20:00:00Z",
            }
        },
    )

    id: UUID
    slug: str
    title: str
    summary: str
    graduate_profile: str
    duration_semesters: int
    shifts: list[str]
    admission_forms: list[str]
    created_at: datetime
    updated_at: datetime


class CourseInfoAdminOut(_AdminAuditFields):
    slug: str
    title: str
    summary: str
    graduate_profile: str
    duration_semesters: int
    shifts: list[str]
    admission_forms: list[str]


class _CurriculumSubjectBase(BaseModel):
    code: str = Field(min_length=1, max_length=32)
    name: str = Field(min_length=1, max_length=150)
    semester: int = Field(ge=1, le=6)
    workload_hours: int = Field(gt=0, le=_SMALLINT_MAX)
    description: str = Field(min_length=1)

    @field_validator("code", "name", "description", mode="before")
    @classmethod
    def _strip_text_fields(cls, value: object) -> object:
        return _strip_str(value)


class CurriculumSubjectCreate(_CurriculumSubjectBase):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "code": "DSM101",
                "name": "Algoritmos e Lógica de Programação",
                "semester": 1,
                "workload_hours": 80,
                "description": "Fundamentos de lógica e estruturas de controle.",
                "status": "pendente_aprovacao",
            }
        }
    )

    status: ContentStatus = "pendente_aprovacao"


class CurriculumSubjectUpdate(_CurriculumSubjectBase):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "code": "DSM101",
                "name": "Algoritmos e Lógica de Programação",
                "semester": 1,
                "workload_hours": 80,
                "description": "Ementa revisada de algoritmos.",
            }
        }
    )


class CurriculumSubjectPublicOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    code: str
    name: str
    semester: int
    workload_hours: int
    description: str
    created_at: datetime
    updated_at: datetime


class CurriculumSubjectAdminOut(_AdminAuditFields):
    code: str
    name: str
    semester: int
    workload_hours: int
    description: str


class _ProjectBase(BaseModel):
    title: str = Field(min_length=1, max_length=180)
    summary: str = Field(min_length=1, max_length=400)
    description: str = Field(min_length=1)
    image_url: str | None = None
    technologies: list[str] = Field(default_factory=list)
    semester_label: str = Field(min_length=1, max_length=32)
    authors: list[str] = Field(default_factory=list)
    repository_url: str | None = None

    @field_validator("title", "summary", "description", "semester_label", mode="before")
    @classmethod
    def _strip_text_fields(cls, value: object) -> object:
        return _strip_str(value)

    @field_validator("image_url", "repository_url", mode="before")
    @classmethod
    def _strip_urls(cls, value: object) -> object:
        return _strip_optional_str(value)

    @field_validator("technologies", "authors", mode="after")
    @classmethod
    def _normalize_lists(cls, value: list[str]) -> list[str]:
        return _strip_str_list(value)


class ProjectCreate(_ProjectBase):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "title": "DSM Conecta",
                "summary": "Plataforma interativa de divulgação do curso DSM.",
                "description": "Aplicativo Flutter, Gateway FastAPI e telemetria IoT.",
                "image_url": "https://cdn.example.com/projects/dsm-conecta.png",
                "technologies": ["Flutter", "Python", "FastAPI", "TimescaleDB"],
                "semester_label": "4º Semestre",
                "authors": ["Equipe DSM"],
                "repository_url": "https://github.com/CaioMtho/dsm-conecta",
                "status": "pendente_aprovacao",
            }
        }
    )

    status: ContentStatus = "pendente_aprovacao"


class ProjectUpdate(_ProjectBase):
    pass


class ProjectPublicOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    title: str
    summary: str
    description: str
    image_url: str | None = None
    technologies: list[str]
    semester_label: str
    authors: list[str]
    repository_url: str | None = None
    created_at: datetime
    updated_at: datetime


class ProjectAdminOut(_AdminAuditFields):
    title: str
    summary: str
    description: str
    image_url: str | None = None
    technologies: list[str]
    semester_label: str
    authors: list[str]
    repository_url: str | None = None


class _TestimonialBase(BaseModel):
    author_name: str = Field(min_length=1, max_length=120)
    author_role: AuthorRole
    graduation_year: int | None = Field(default=None, ge=2015, le=2100)
    quote: str = Field(min_length=1)
    photo_url: str | None = None

    @field_validator("author_name", "quote", mode="before")
    @classmethod
    def _strip_text_fields(cls, value: object) -> object:
        return _strip_str(value)

    @field_validator("photo_url", mode="before")
    @classmethod
    def _strip_photo_url(cls, value: object) -> object:
        return _strip_optional_str(value)


class TestimonialCreate(_TestimonialBase):
    __test__: ClassVar[bool] = False
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "author_name": "Ana Silva",
                "author_role": "egresso",
                "graduation_year": 2025,
                "quote": "O curso DSM abriu portas no mercado de desenvolvimento.",
                "photo_url": "https://cdn.example.com/photos/ana.jpg",
                "status": "pendente_aprovacao",
            }
        }
    )

    status: ContentStatus = "pendente_aprovacao"


class TestimonialUpdate(_TestimonialBase):
    __test__: ClassVar[bool] = False


class TestimonialPublicOut(BaseModel):
    __test__: ClassVar[bool] = False
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    author_name: str
    author_role: AuthorRole
    graduation_year: int | None = None
    quote: str
    photo_url: str | None = None
    created_at: datetime
    updated_at: datetime


class TestimonialAdminOut(_AdminAuditFields):
    __test__: ClassVar[bool] = False
    author_name: str
    author_role: AuthorRole
    graduation_year: int | None = None
    quote: str
    photo_url: str | None = None


class _EventBase(BaseModel):
    title: str = Field(min_length=1, max_length=180)
    description: str = Field(min_length=1)
    event_type: EventType
    location_name: str = Field(min_length=1, max_length=200)
    latitude: float | None = Field(default=None, ge=-90.0, le=90.0)
    longitude: float | None = Field(default=None, ge=-180.0, le=180.0)
    starts_at: datetime
    ends_at: datetime
    qr_token: str | None = Field(default=None, min_length=1, max_length=64)

    @field_validator("title", "description", "location_name", mode="before")
    @classmethod
    def _strip_text_fields(cls, value: object) -> object:
        return _strip_str(value)

    @field_validator("qr_token", mode="before")
    @classmethod
    def _strip_qr_token(cls, value: object) -> object:
        return _strip_optional_str(value)

    @field_validator("starts_at", "ends_at")
    @classmethod
    def _normalize_datetime_utc(cls, value: datetime) -> datetime:
        return _ensure_utc(value)

    @model_validator(mode="after")
    def _validate_window(self) -> _EventBase:
        if self.ends_at <= self.starts_at:
            raise ValueError("ends_at deve ser estritamente posterior a starts_at.")
        return self


class EventCreate(_EventBase):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "title": "Feira de Tecnologia DSM",
                "description": "Exposição aberta de projetos do curso.",
                "event_type": "feira",
                "location_name": "Fatec Franca - Auditório Principal",
                "latitude": -20.5386,
                "longitude": -47.4008,
                "starts_at": "2026-11-22T14:00:00Z",
                "ends_at": "2026-11-22T18:00:00Z",
                "status": "pendente_aprovacao",
            }
        }
    )

    status: ContentStatus = "pendente_aprovacao"


class EventUpdate(_EventBase):
    pass


class EventPublicOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    title: str
    description: str
    event_type: EventType
    location_name: str
    latitude: float | None = None
    longitude: float | None = None
    starts_at: datetime
    ends_at: datetime
    created_at: datetime
    updated_at: datetime


class EventAdminOut(_AdminAuditFields):
    title: str
    description: str
    event_type: EventType
    location_name: str
    latitude: float | None = None
    longitude: float | None = None
    starts_at: datetime
    ends_at: datetime
    qr_token: str


class _FaqBase(BaseModel):
    question: str = Field(min_length=1, max_length=300)
    answer: str = Field(min_length=1)
    display_order: int = Field(default=0, ge=_INT32_MIN, le=_INT32_MAX)

    @field_validator("question", "answer", mode="before")
    @classmethod
    def _strip_text_fields(cls, value: object) -> object:
        return _strip_str(value)


class FaqCreate(_FaqBase):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "question": "O curso DSM é gratuito?",
                "answer": "Sim, por ser oferecido pela Fatec, é 100% gratuito.",
                "display_order": 1,
                "status": "pendente_aprovacao",
            }
        }
    )

    status: ContentStatus = "pendente_aprovacao"


class FaqUpdate(_FaqBase):
    pass


class FaqPublicOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    question: str
    answer: str
    display_order: int
    created_at: datetime
    updated_at: datetime


class FaqAdminOut(_AdminAuditFields):
    question: str
    answer: str
    display_order: int


class QuizOptionInput(BaseModel):
    label: str = Field(min_length=1, max_length=300)
    display_order: int = Field(default=0, ge=_INT32_MIN, le=_INT32_MAX)
    weight_frontend_mobile: int = Field(default=0, ge=0, le=_SMALLINT_MAX)
    weight_backend_dados: int = Field(default=0, ge=0, le=_SMALLINT_MAX)
    weight_infra_iot: int = Field(default=0, ge=0, le=_SMALLINT_MAX)
    weight_fullstack: int = Field(default=0, ge=0, le=_SMALLINT_MAX)

    @field_validator("label", mode="before")
    @classmethod
    def _strip_label(cls, value: object) -> object:
        return _strip_str(value)

    @model_validator(mode="after")
    def _require_positive_weight(self) -> QuizOptionInput:
        total_weight = (
            self.weight_frontend_mobile
            + self.weight_backend_dados
            + self.weight_infra_iot
            + self.weight_fullstack
        )
        if total_weight <= 0:
            raise ValueError(
                "Cada alternativa deve possuir ao menos um peso maior que zero."
            )
        return self


class _QuizQuestionBase(BaseModel):
    prompt: str = Field(min_length=1)
    display_order: int = Field(default=0, ge=_INT32_MIN, le=_INT32_MAX)
    options: list[QuizOptionInput] = Field(min_length=2)

    @field_validator("prompt", mode="before")
    @classmethod
    def _strip_prompt(cls, value: object) -> object:
        return _strip_str(value)


class QuizQuestionCreate(_QuizQuestionBase):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "prompt": "Qual atividade você mais gosta em um projeto de software?",
                "display_order": 1,
                "status": "pendente_aprovacao",
                "options": [
                    {
                        "label": "Criar telas intuitivas para mobile e web",
                        "display_order": 1,
                        "weight_frontend_mobile": 3,
                        "weight_backend_dados": 0,
                        "weight_infra_iot": 0,
                        "weight_fullstack": 1,
                    },
                    {
                        "label": "Projetar APIs e modelar bancos de dados",
                        "display_order": 2,
                        "weight_frontend_mobile": 0,
                        "weight_backend_dados": 3,
                        "weight_infra_iot": 0,
                        "weight_fullstack": 1,
                    },
                ],
            }
        }
    )

    status: ContentStatus = "pendente_aprovacao"


class QuizQuestionUpdate(_QuizQuestionBase):
    pass


class QuizOptionPublicOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    label: str
    display_order: int


class QuizQuestionPublicOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    prompt: str
    display_order: int
    options: list[QuizOptionPublicOut]


class QuizOptionAdminOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    label: str
    display_order: int
    weight_frontend_mobile: int
    weight_backend_dados: int
    weight_infra_iot: int
    weight_fullstack: int


class QuizQuestionAdminOut(_AdminAuditFields):
    prompt: str
    display_order: int
    options: list[QuizOptionAdminOut]


class ContactMessageAdminOut(BaseModel):
    model_config = ConfigDict(
        from_attributes=True,
        json_schema_extra={
            "example": {
                "id": "550e8400-e29b-41d4-a716-446655440099",
                "session_id": "550e8400-e29b-41d4-a716-446655440010",
                "sender_name": "João Visitante",
                "sender_email": "joao@example.com",
                "subject": "Dúvida sobre vestibular",
                "message": "Quando abrem as inscrições do próximo semestre?",
                "is_resolved": False,
                "resolved_by": None,
                "resolved_at": None,
                "created_at": "2026-11-22T20:00:00Z",
            }
        },
    )

    id: UUID
    session_id: UUID | None = None
    sender_name: str | None = None
    sender_email: str | None = None
    subject: str
    message: str
    is_resolved: bool
    resolved_by: UUID | None = None
    resolved_at: datetime | None = None
    created_at: datetime


class ContactMessageResolveRequest(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={"example": {"is_resolved": True}},
    )

    is_resolved: bool
