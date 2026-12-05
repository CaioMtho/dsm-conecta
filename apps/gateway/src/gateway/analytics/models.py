from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

AnomalyReason = Literal[
    "zscore_exceeded",
    "spike_from_zero_baseline",
    "flat_baseline_spike",
]


class TopContentItem(BaseModel):
    screen_name: str
    access_count: int = Field(ge=0)


class QuizProfileMetric(BaseModel):
    count: int = Field(ge=0)
    percentage: float = Field(ge=0.0, le=100.0)


class AnomalyStatus(BaseModel):
    bucket_size_seconds: int = Field(gt=0)
    current_count: int = Field(ge=0)
    moving_average: float
    std_dev: float = Field(ge=0.0)
    z_score: float | None
    threshold: float
    is_anomaly: bool


class AnomalyAlert(BaseModel):
    alert_id: str
    detected_at: datetime
    window: str
    bucket_size_seconds: int = Field(gt=0)
    current_count: int = Field(ge=0)
    moving_average: float
    std_dev: float = Field(ge=0.0)
    z_score: float | None
    threshold: float
    reason: AnomalyReason


class RealtimeSnapshot(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "window": "5m",
                "generated_at": "2026-12-05T18:00:00Z",
                "active_visitors": 18,
                "total_events": 142,
                "stand_visitor_count": 35,
                "event_checkins": {"550e8400-e29b-41d4-a716-446655440010": 12},
                "top_contents": [{"screen_name": "/projects", "access_count": 48}],
                "quiz_distribution": {
                    "frontend_mobile": {"count": 5, "percentage": 25.0},
                    "backend_dados": {"count": 7, "percentage": 35.0},
                    "infra_iot": {"count": 3, "percentage": 15.0},
                    "fullstack": {"count": 5, "percentage": 25.0},
                },
                "anomaly_status": {
                    "bucket_size_seconds": 10,
                    "current_count": 6,
                    "moving_average": 4.2,
                    "std_dev": 1.1,
                    "z_score": 1.64,
                    "threshold": 2.0,
                    "is_anomaly": False,
                },
                "recent_alerts": [],
            }
        }
    )

    window: str
    generated_at: datetime
    active_visitors: int = Field(ge=0)
    total_events: int = Field(ge=0)
    stand_visitor_count: int = Field(ge=0)
    event_checkins: dict[str, int]
    top_contents: list[TopContentItem]
    quiz_distribution: dict[str, QuizProfileMetric]
    anomaly_status: AnomalyStatus
    recent_alerts: list[AnomalyAlert]


@dataclass(slots=True, frozen=True)
class IngestResult:
    accepted: bool
    duplicate: bool = False
    discard_reason: str | None = None
    alert: AnomalyAlert | None = None
