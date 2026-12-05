from __future__ import annotations

from collections.abc import Sequence
from dataclasses import dataclass

from gateway.errors import AppError
from gateway.repositories.visitor_interactions_repo import (
    QuizOptionWeightRecord,
    QuizRepositoryProtocol,
)
from gateway.schemas.visitor_interactions import (
    QuizSubmissionCreate,
    QuizSubmissionResponse,
)
from gateway.services.quiz_profiles import (
    QUIZ_DISCLAIMER,
    QUIZ_PROFILE_KEYS,
    QUIZ_PROFILES,
    QUIZ_TIE_BREAK_ORDER,
    QuizProfileKey,
)


@dataclass(frozen=True)
class QuizCalculationResult:
    scores: dict[QuizProfileKey, int]
    percentages: dict[QuizProfileKey, float]
    dominant_profile: QuizProfileKey


def calculate_quiz_result(
    selected_options: Sequence[QuizOptionWeightRecord],
) -> QuizCalculationResult:
    scores: dict[QuizProfileKey, int] = {
        "frontend_mobile": sum(opt.weight_frontend_mobile for opt in selected_options),
        "backend_dados": sum(opt.weight_backend_dados for opt in selected_options),
        "infra_iot": sum(opt.weight_infra_iot for opt in selected_options),
        "fullstack": sum(opt.weight_fullstack for opt in selected_options),
    }

    total = sum(scores.values())
    if total > 0:
        percentages: dict[QuizProfileKey, float] = {
            profile: round(scores[profile] / total * 100, 2)
            for profile in QUIZ_PROFILE_KEYS
        }
    else:
        percentages = {profile: 25.0 for profile in QUIZ_PROFILE_KEYS}

    dominant_profile = max(QUIZ_TIE_BREAK_ORDER, key=lambda profile: scores[profile])
    return QuizCalculationResult(
        scores=scores,
        percentages=percentages,
        dominant_profile=dominant_profile,
    )


class QuizService:
    def __init__(self, *, repo: QuizRepositoryProtocol) -> None:
        self._repo = repo

    async def submit_quiz(
        self, payload: QuizSubmissionCreate
    ) -> QuizSubmissionResponse:
        published_question_ids = await self._repo.list_published_question_ids()
        if not published_question_ids:
            raise AppError(
                status_code=422,
                code="quiz_not_available",
                message="O questionário vocacional não possui questões publicadas.",
            )

        published_set = set(published_question_ids)
        submitted_question_ids = [answer.question_id for answer in payload.answers]
        submitted_set = set(submitted_question_ids)

        if len(submitted_question_ids) != len(submitted_set) or not published_set.issubset(
            submitted_set
        ):
            raise AppError(
                status_code=422,
                code="incomplete_quiz_answers",
                message=(
                    "Todas as questões publicadas devem ser respondidas exatamente uma vez."
                ),
            )

        options = await self._repo.list_options_for_questions(published_question_ids)
        options_by_pair = {(opt.question_id, opt.id): opt for opt in options}

        selected_options: list[QuizOptionWeightRecord] = []
        for answer in payload.answers:
            option = options_by_pair.get((answer.question_id, answer.option_id))
            if option is None:
                raise AppError(
                    status_code=422,
                    code="invalid_quiz_option",
                    message=(
                        "Uma ou mais alternativas informadas não pertencem à questão publicada."
                    ),
                )
            selected_options.append(option)

        calculation = calculate_quiz_result(selected_options)
        profile_info = QUIZ_PROFILES[calculation.dominant_profile]

        serialized_answers = [
            {
                "question_id": str(answer.question_id),
                "option_id": str(answer.option_id),
            }
            for answer in payload.answers
        ]
        created = await self._repo.create_submission(
            session_id=payload.session_id,
            answers=serialized_answers,
            scores=dict(calculation.scores),
            percentages=dict(calculation.percentages),
            dominant_profile=calculation.dominant_profile,
        )

        return QuizSubmissionResponse(
            submission_id=created.id,
            session_id=payload.session_id,
            dominant_profile=calculation.dominant_profile,
            profile_title=profile_info.title,
            profile_description=profile_info.description,
            scores=calculation.scores,
            percentages=calculation.percentages,
            disclaimer=QUIZ_DISCLAIMER,
            submitted_at=created.submitted_at,
        )
