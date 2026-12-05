from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field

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
