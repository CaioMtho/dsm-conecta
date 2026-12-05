from __future__ import annotations

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from gateway.analytics.models import QuizProfileMetric, TopContentItem


class PublicRealtimeSnapshot(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "window": "5m",
                "generated_at": "2026-12-05T18:00:00Z",
                "active_visitors": 18,
                "suppressed_below_threshold": False,
                "total_events": 142,
                "stand_visitor_count": 35,
                "event_checkins": {"550e8400-e29b-41d4-a716-446655440010": 12},
                "top_contents": [{"screen_name": "/projects", "access_count": 48}],
                "quiz_distribution": {
                    "backend_dados": {"count": 12, "percentage": 54.55},
                    "fullstack": {"count": 10, "percentage": 45.45},
                },
            }
        }
    )

    window: str
    generated_at: datetime
    active_visitors: int | None = Field(default=None, ge=0)
    suppressed_below_threshold: bool
    total_events: int | None = Field(default=None, ge=0)
    stand_visitor_count: int | None = Field(default=None, ge=0)
    event_checkins: dict[str, int]
    top_contents: list[TopContentItem]
    quiz_distribution: dict[str, QuizProfileMetric]


class HistoricalMetricItem(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "bucket": "2026-12-05T18:00:00Z",
                "category": "interacao_tela",
                "source": "app_mobile",
                "screen_name": "/projects",
                "event_ref_id": "",
                "quiz_profile": "",
                "event_count": 48,
                "visitor_count_sum": 0,
                "avg_duration_seconds": 4.25,
            }
        }
    )

    bucket: datetime
    category: str
    source: str
    screen_name: str
    event_ref_id: str
    quiz_profile: str
    event_count: int = Field(ge=0)
    visitor_count_sum: int = Field(ge=0)
    avg_duration_seconds: float | None = None


class PrivacyPolicyMetadata(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "example": {
                "min_group_size": 10,
                "anonymized": True,
            }
        }
    )

    min_group_size: int = 10
    anonymized: bool = True


class HistoricalMetricsResponse(BaseModel):
    model_config = ConfigDict(
        populate_by_name=True,
        json_schema_extra={
            "example": {
                "granularity": "hour",
                "from": "2026-12-04T18:00:00Z",
                "to": "2026-12-05T18:00:00Z",
                "category": None,
                "source": None,
                "items": [],
            }
        },
    )

    granularity: Literal["hour", "day"]
    from_dt: datetime = Field(alias="from", serialization_alias="from")
    to_dt: datetime = Field(alias="to", serialization_alias="to")
    category: str | None = None
    source: str | None = None
    items: list[HistoricalMetricItem]


class PublicMetricsResponse(BaseModel):
    model_config = ConfigDict(
        populate_by_name=True,
        json_schema_extra={
            "example": {
                "granularity": "day",
                "from": "2026-11-05T18:00:00Z",
                "to": "2026-12-05T18:00:00Z",
                "privacy_policy": {"min_group_size": 10, "anonymized": True},
                "items": [],
            }
        },
    )

    granularity: Literal["hour", "day"]
    from_dt: datetime = Field(alias="from", serialization_alias="from")
    to_dt: datetime = Field(alias="to", serialization_alias="to")
    privacy_policy: PrivacyPolicyMetadata = Field(
        default_factory=PrivacyPolicyMetadata
    )
    items: list[HistoricalMetricItem]


class ExportMetricsJsonResponse(BaseModel):
    model_config = ConfigDict(
        populate_by_name=True,
        json_schema_extra={
            "example": {
                "granularity": "day",
                "from": "2026-11-05T18:00:00Z",
                "to": "2026-12-05T18:00:00Z",
                "public_only": False,
                "privacy_policy": {"min_group_size": 10, "anonymized": False},
                "items": [],
            }
        },
    )

    granularity: Literal["hour", "day"]
    from_dt: datetime = Field(alias="from", serialization_alias="from")
    to_dt: datetime = Field(alias="to", serialization_alias="to")
    public_only: bool = False
    privacy_policy: PrivacyPolicyMetadata
    items: list[HistoricalMetricItem]
