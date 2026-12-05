from __future__ import annotations

from datetime import UTC, datetime
from uuid import UUID, uuid4

import pytest
from gateway.config import GatewaySettings
from gateway.errors import AppError
from gateway.main import create_app
from gateway.repositories.visitor_interactions_repo import (
    QuizOptionWeightRecord,
    QuizSubmissionCreatedRecord,
)
from gateway.routers.visitor_interactions import get_quiz_service
from gateway.services.quiz_profiles import (
    QUIZ_DISCLAIMER,
    QUIZ_PROFILES,
    QUIZ_TIE_BREAK_ORDER,
)
from gateway.services.quiz_service import QuizService, calculate_quiz_result
from httpx import ASGITransport, AsyncClient


class InMemoryQuizRepository:
    def __init__(self) -> None:
        self.published_question_ids: list[UUID] = []
        self.options: dict[tuple[UUID, UUID], QuizOptionWeightRecord] = {}
        self.submissions: list[dict] = []

    def add_question(
        self,
        *,
        question_id: UUID | None = None,
        published: bool = True,
    ) -> UUID:
        qid = question_id or uuid4()
        if published:
            self.published_question_ids.append(qid)
        return qid

    def add_option(
        self,
        question_id: UUID,
        *,
        option_id: UUID | None = None,
        frontend_mobile: int = 0,
        backend_dados: int = 0,
        infra_iot: int = 0,
        fullstack: int = 0,
    ) -> UUID:
        oid = option_id or uuid4()
        self.options[(question_id, oid)] = QuizOptionWeightRecord(
            id=oid,
            question_id=question_id,
            weight_frontend_mobile=frontend_mobile,
            weight_backend_dados=backend_dados,
            weight_infra_iot=infra_iot,
            weight_fullstack=fullstack,
        )
        return oid

    async def list_published_question_ids(self) -> list[UUID]:
        return list(self.published_question_ids)

    async def list_options_for_questions(
        self, question_ids: list[UUID]
    ) -> list[QuizOptionWeightRecord]:
        qset = set(question_ids)
        return [
            opt for opt in self.options.values() if opt.question_id in qset
        ]

    async def create_submission(
        self,
        *,
        session_id: UUID,
        answers: list[dict[str, str]],
        scores: dict[str, int],
        percentages: dict[str, float],
        dominant_profile: str,
    ) -> QuizSubmissionCreatedRecord:
        submission_id = uuid4()
        submitted_at = datetime.now(UTC)
        self.submissions.append(
            {
                "id": submission_id,
                "session_id": session_id,
                "answers": answers,
                "scores": scores,
                "percentages": percentages,
                "dominant_profile": dominant_profile,
                "submitted_at": submitted_at,
            }
        )
        return QuizSubmissionCreatedRecord(
            id=submission_id,
            submitted_at=submitted_at,
        )


@pytest.fixture
def quiz_repo() -> InMemoryQuizRepository:
    return InMemoryQuizRepository()


@pytest.fixture
def quiz_service(quiz_repo: InMemoryQuizRepository) -> QuizService:
    return QuizService(repo=quiz_repo)


@pytest.fixture
async def quiz_client(
    test_settings: GatewaySettings,
    quiz_service: QuizService,
):
    app = create_app(settings=test_settings, init_db=False)
    app.dependency_overrides[get_quiz_service] = lambda: quiz_service
    transport = ASGITransport(app=app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://testserver") as ac:
        yield ac


def test_quiz_profiles_catalog_and_rn06_disclaimer():
    assert QUIZ_TIE_BREAK_ORDER == (
        "fullstack",
        "frontend_mobile",
        "backend_dados",
        "infra_iot",
    )
    assert set(QUIZ_PROFILES.keys()) == {
        "frontend_mobile",
        "backend_dados",
        "infra_iot",
        "fullstack",
    }
    assert (
        QUIZ_PROFILES["frontend_mobile"].title
        == "Interfaces & Aplicações Multiplataforma"
    )
    assert (
        QUIZ_PROFILES["backend_dados"].title
        == "Back-end, APIs & Engenharia de Dados"
    )
    assert (
        QUIZ_PROFILES["infra_iot"].title
        == "Sistemas Distribuídos, Mensageria & IoT"
    )
    assert (
        QUIZ_PROFILES["fullstack"].title
        == "Desenvolvimento Full-Stack Multiplataforma"
    )
    for profile in QUIZ_PROFILES.values():
        assert len(profile.description.strip()) > 20

    assert (
        QUIZ_DISCLAIMER
        == "Este resultado tem caráter exclusivamente orientativo e não produz "
        "qualquer efeito sobre o processo seletivo do curso."
    )


def test_calculate_quiz_result_scores_and_percentages():
    options = [
        QuizOptionWeightRecord(
            id=uuid4(),
            question_id=uuid4(),
            weight_frontend_mobile=4,
            weight_backend_dados=2,
            weight_infra_iot=1,
            weight_fullstack=3,
        ),
        QuizOptionWeightRecord(
            id=uuid4(),
            question_id=uuid4(),
            weight_frontend_mobile=0,
            weight_backend_dados=2,
            weight_infra_iot=1,
            weight_fullstack=3,
        ),
    ]

    result = calculate_quiz_result(options)

    assert result.scores == {
        "frontend_mobile": 4,
        "backend_dados": 4,
        "infra_iot": 2,
        "fullstack": 6,
    }
    assert result.percentages == {
        "frontend_mobile": 25.0,
        "backend_dados": 25.0,
        "infra_iot": 12.5,
        "fullstack": 37.5,
    }
    assert result.dominant_profile == "fullstack"


def test_calculate_quiz_result_handles_zero_total_weights():
    options = [
        QuizOptionWeightRecord(
            id=uuid4(),
            question_id=uuid4(),
            weight_frontend_mobile=0,
            weight_backend_dados=0,
            weight_infra_iot=0,
            weight_fullstack=0,
        )
    ]

    result = calculate_quiz_result(options)

    assert result.scores == {
        "frontend_mobile": 0,
        "backend_dados": 0,
        "infra_iot": 0,
        "fullstack": 0,
    }
    assert result.percentages == {
        "frontend_mobile": 25.0,
        "backend_dados": 25.0,
        "infra_iot": 25.0,
        "fullstack": 25.0,
    }
    assert result.dominant_profile == "fullstack"


def test_calculate_quiz_result_rounds_percentages_to_two_decimals():
    options = [
        QuizOptionWeightRecord(
            id=uuid4(),
            question_id=uuid4(),
            weight_frontend_mobile=1,
            weight_backend_dados=1,
            weight_infra_iot=1,
            weight_fullstack=0,
        )
    ]

    result = calculate_quiz_result(options)

    assert result.percentages == {
        "frontend_mobile": 33.33,
        "backend_dados": 33.33,
        "infra_iot": 33.33,
        "fullstack": 0.0,
    }
    assert result.dominant_profile == "frontend_mobile"


@pytest.mark.parametrize(
    ("weights", "expected_dominant"),
    [
        ((5, 5, 5, 5), "fullstack"),
        ((5, 3, 2, 5), "fullstack"),
        ((5, 5, 2, 3), "frontend_mobile"),
        ((5, 2, 5, 3), "frontend_mobile"),
        ((2, 5, 5, 3), "backend_dados"),
        ((1, 2, 6, 3), "infra_iot"),
    ],
)
def test_calculate_quiz_result_deterministic_tie_break(
    weights: tuple[int, int, int, int],
    expected_dominant: str,
):
    fm, bd, ii, fs = weights
    options = [
        QuizOptionWeightRecord(
            id=uuid4(),
            question_id=uuid4(),
            weight_frontend_mobile=fm,
            weight_backend_dados=bd,
            weight_infra_iot=ii,
            weight_fullstack=fs,
        )
    ]
    result = calculate_quiz_result(options)
    assert result.dominant_profile == expected_dominant


async def test_submit_quiz_returns_422_when_no_published_questions(
    quiz_client: AsyncClient,
):
    resp = await quiz_client.post(
        "/api/v1/quiz/submissions",
        json={
            "session_id": str(uuid4()),
            "answers": [],
        },
    )
    assert resp.status_code == 422
    assert resp.json()["error"]["code"] == "quiz_not_available"


async def test_submit_quiz_returns_422_for_incomplete_or_duplicate_answers(
    quiz_client: AsyncClient,
    quiz_repo: InMemoryQuizRepository,
):
    q1 = quiz_repo.add_question(published=True)
    q2 = quiz_repo.add_question(published=True)
    o1 = quiz_repo.add_option(q1, frontend_mobile=3)
    o2 = quiz_repo.add_option(q2, backend_dados=3)

    missing_resp = await quiz_client.post(
        "/api/v1/quiz/submissions",
        json={
            "session_id": str(uuid4()),
            "answers": [{"question_id": str(q1), "option_id": str(o1)}],
        },
    )
    assert missing_resp.status_code == 422
    assert missing_resp.json()["error"]["code"] == "incomplete_quiz_answers"

    duplicate_resp = await quiz_client.post(
        "/api/v1/quiz/submissions",
        json={
            "session_id": str(uuid4()),
            "answers": [
                {"question_id": str(q1), "option_id": str(o1)},
                {"question_id": str(q1), "option_id": str(o1)},
                {"question_id": str(q2), "option_id": str(o2)},
            ],
        },
    )
    assert duplicate_resp.status_code == 422
    assert duplicate_resp.json()["error"]["code"] == "incomplete_quiz_answers"


async def test_submit_quiz_returns_422_for_invalid_option_or_unpublished_question(
    quiz_client: AsyncClient,
    quiz_repo: InMemoryQuizRepository,
):
    q1 = quiz_repo.add_question(published=True)
    q2 = quiz_repo.add_question(published=True)
    q_draft = quiz_repo.add_question(published=False)
    o1 = quiz_repo.add_option(q1, frontend_mobile=2)
    o2 = quiz_repo.add_option(q2, backend_dados=2)
    o_draft = quiz_repo.add_option(q_draft, infra_iot=5)

    swapped_option_resp = await quiz_client.post(
        "/api/v1/quiz/submissions",
        json={
            "session_id": str(uuid4()),
            "answers": [
                {"question_id": str(q1), "option_id": str(o2)},
                {"question_id": str(q2), "option_id": str(o1)},
            ],
        },
    )
    assert swapped_option_resp.status_code == 422
    assert swapped_option_resp.json()["error"]["code"] == "invalid_quiz_option"

    unknown_option_resp = await quiz_client.post(
        "/api/v1/quiz/submissions",
        json={
            "session_id": str(uuid4()),
            "answers": [
                {"question_id": str(q1), "option_id": str(uuid4())},
                {"question_id": str(q2), "option_id": str(o2)},
            ],
        },
    )
    assert unknown_option_resp.status_code == 422
    assert unknown_option_resp.json()["error"]["code"] == "invalid_quiz_option"

    extra_draft_resp = await quiz_client.post(
        "/api/v1/quiz/submissions",
        json={
            "session_id": str(uuid4()),
            "answers": [
                {"question_id": str(q1), "option_id": str(o1)},
                {"question_id": str(q2), "option_id": str(o2)},
                {"question_id": str(q_draft), "option_id": str(o_draft)},
            ],
        },
    )
    assert extra_draft_resp.status_code == 422
    assert extra_draft_resp.json()["error"]["code"] == "invalid_quiz_option"


async def test_submit_quiz_returns_201_with_disclaimer_and_persists_without_mqtt(
    quiz_client: AsyncClient,
    quiz_repo: InMemoryQuizRepository,
):
    q1 = quiz_repo.add_question(published=True)
    q2 = quiz_repo.add_question(published=True)
    _draft = quiz_repo.add_question(published=False)
    o1 = quiz_repo.add_option(
        q1,
        frontend_mobile=4,
        backend_dados=2,
        infra_iot=1,
        fullstack=3,
    )
    o2 = quiz_repo.add_option(
        q2,
        frontend_mobile=0,
        backend_dados=2,
        infra_iot=1,
        fullstack=3,
    )

    session_id = uuid4()
    resp = await quiz_client.post(
        "/api/v1/quiz/submissions",
        json={
            "session_id": str(session_id),
            "answers": [
                {"question_id": str(q1), "option_id": str(o1)},
                {"question_id": str(q2), "option_id": str(o2)},
            ],
        },
    )

    assert resp.status_code == 201
    body = resp.json()
    assert UUID(body["submission_id"]) == quiz_repo.submissions[0]["id"]
    assert body["session_id"] == str(session_id)
    assert body["dominant_profile"] == "fullstack"
    assert body["profile_title"] == "Desenvolvimento Full-Stack Multiplataforma"
    assert body["profile_description"] == QUIZ_PROFILES["fullstack"].description
    assert body["scores"] == {
        "frontend_mobile": 4,
        "backend_dados": 4,
        "infra_iot": 2,
        "fullstack": 6,
    }
    assert body["percentages"] == {
        "frontend_mobile": 25.0,
        "backend_dados": 25.0,
        "infra_iot": 12.5,
        "fullstack": 37.5,
    }
    assert body["disclaimer"] == QUIZ_DISCLAIMER
    assert datetime.fromisoformat(body["submitted_at"]).tzinfo is not None

    persisted = quiz_repo.submissions[0]
    assert persisted["session_id"] == session_id
    assert persisted["dominant_profile"] == "fullstack"
    assert persisted["answers"] == [
        {"question_id": str(q1), "option_id": str(o1)},
        {"question_id": str(q2), "option_id": str(o2)},
    ]


async def test_quiz_service_raises_app_error_directly_when_unavailable(
    quiz_service: QuizService,
):
    from gateway.schemas.visitor_interactions import QuizSubmissionCreate

    with pytest.raises(AppError) as exc_info:
        await quiz_service.submit_quiz(
            QuizSubmissionCreate(session_id=uuid4(), answers=[])
        )
    assert exc_info.value.status_code == 422
    assert exc_info.value.code == "quiz_not_available"
