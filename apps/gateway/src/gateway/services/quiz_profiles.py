from __future__ import annotations

from dataclasses import dataclass
from typing import Literal

QuizProfileKey = Literal[
    "frontend_mobile",
    "backend_dados",
    "infra_iot",
    "fullstack",
]

QUIZ_PROFILE_KEYS: tuple[QuizProfileKey, ...] = (
    "frontend_mobile",
    "backend_dados",
    "infra_iot",
    "fullstack",
)

QUIZ_TIE_BREAK_ORDER: tuple[QuizProfileKey, ...] = (
    "fullstack",
    "frontend_mobile",
    "backend_dados",
    "infra_iot",
)

QUIZ_DISCLAIMER = (
    "Este resultado tem caráter exclusivamente orientativo e não produz "
    "qualquer efeito sobre o processo seletivo do curso."
)


@dataclass(frozen=True)
class QuizProfileInfo:
    key: QuizProfileKey
    title: str
    description: str


QUIZ_PROFILES: dict[QuizProfileKey, QuizProfileInfo] = {
    "frontend_mobile": QuizProfileInfo(
        key="frontend_mobile",
        title="Interfaces & Aplicações Multiplataforma",
        description=(
            "Foco em Flutter, UI/UX, acessibilidade e experiência em "
            "dispositivos móveis, web e desktop."
        ),
    ),
    "backend_dados": QuizProfileInfo(
        key="backend_dados",
        title="Back-end, APIs & Engenharia de Dados",
        description=(
            "Foco em APIs distribuídas, bancos de série temporal, "
            "modelagem e análise de dados."
        ),
    ),
    "infra_iot": QuizProfileInfo(
        key="infra_iot",
        title="Sistemas Distribuídos, Mensageria & IoT",
        description=(
            "Foco em protocolos MQTT, containers, sensores, redes e escalabilidade."
        ),
    ),
    "fullstack": QuizProfileInfo(
        key="fullstack",
        title="Desenvolvimento Full-Stack Multiplataforma",
        description=(
            "Perfil equilibrado entre interface, back-end, dados e "
            "integração distribuída."
        ),
    ),
}
