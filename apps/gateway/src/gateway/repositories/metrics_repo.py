from __future__ import annotations

from collections.abc import Mapping
from dataclasses import dataclass
from datetime import datetime
from typing import Any, Literal, Protocol

import asyncpg

Granularity = Literal["hour", "day"]

_AGGREGATE_VIEWS: dict[Granularity, str] = {
    "hour": "telemetry_hourly",
    "day": "telemetry_daily",
}


@dataclass(frozen=True, slots=True)
class HistoricalMetricRow:
    bucket: datetime
    category: str
    source: str
    screen_name: str
    event_ref_id: str
    quiz_profile: str
    event_count: int
    visitor_count_sum: int
    avg_duration_seconds: float | None

    @classmethod
    def from_row(cls, row: Mapping[str, Any]) -> HistoricalMetricRow:
        raw_avg = row["avg_duration_seconds"]
        return cls(
            bucket=row["bucket"],
            category=row["category"],
            source=row["source"],
            screen_name=row["screen_name"],
            event_ref_id=row["event_ref_id"],
            quiz_profile=row["quiz_profile"],
            event_count=int(row["event_count"]),
            visitor_count_sum=int(row["visitor_count_sum"] or 0),
            avg_duration_seconds=float(raw_avg) if raw_avg is not None else None,
        )


class MetricsRepositoryProtocol(Protocol):
    async def query_historical_metrics(
        self,
        *,
        granularity: Granularity,
        from_dt: datetime,
        to_dt: datetime,
        category: str | None = None,
        source: str | None = None,
    ) -> list[HistoricalMetricRow]: ...

    async def query_aggregated_metrics(
        self,
        *,
        granularity: Granularity,
        from_dt: datetime,
        to_dt: datetime,
        min_group_size: int | None = None,
    ) -> list[HistoricalMetricRow]: ...


class MetricsRepository:
    def __init__(self, pool: asyncpg.Pool) -> None:
        self._pool = pool

    async def query_historical_metrics(
        self,
        *,
        granularity: Granularity,
        from_dt: datetime,
        to_dt: datetime,
        category: str | None = None,
        source: str | None = None,
    ) -> list[HistoricalMetricRow]:
        view_name = _AGGREGATE_VIEWS[granularity]
        query = (
            f"SELECT bucket, category, source, screen_name, event_ref_id, quiz_profile, "
            f"event_count, visitor_count_sum, avg_duration_seconds "
            f"FROM {view_name} "
            f"WHERE bucket >= $1 AND bucket <= $2 "
            f"AND ($3::text IS NULL OR category = $3) "
            f"AND ($4::text IS NULL OR source = $4) "
            f"ORDER BY bucket ASC, category ASC, source ASC, screen_name ASC, "
            f"event_ref_id ASC, quiz_profile ASC"
        )
        rows = await self._pool.fetch(query, from_dt, to_dt, category, source)
        return [HistoricalMetricRow.from_row(row) for row in rows]

    async def query_aggregated_metrics(
        self,
        *,
        granularity: Granularity,
        from_dt: datetime,
        to_dt: datetime,
        min_group_size: int | None = None,
    ) -> list[HistoricalMetricRow]:
        view_name = _AGGREGATE_VIEWS[granularity]
        having_clause = (
            "HAVING SUM(event_count) >= 10 "
            if min_group_size == 10
            else (
                "HAVING SUM(event_count) >= $3 "
                if min_group_size is not None
                else ""
            )
        )
        query = (
            f"SELECT bucket, category, source, screen_name, event_ref_id, quiz_profile, "
            f"SUM(event_count)::BIGINT AS event_count, "
            f"COALESCE(SUM(visitor_count_sum), 0)::BIGINT AS visitor_count_sum, "
            f"CASE "
            f"WHEN SUM(CASE WHEN avg_duration_seconds IS NOT NULL THEN event_count ELSE 0 END) > 0 "
            f"THEN SUM(COALESCE(avg_duration_seconds, 0) * "
            f"CASE WHEN avg_duration_seconds IS NOT NULL THEN event_count ELSE 0 END) / "
            f"SUM(CASE WHEN avg_duration_seconds IS NOT NULL THEN event_count ELSE 0 END) "
            f"ELSE NULL "
            f"END AS avg_duration_seconds "
            f"FROM {view_name} "
            f"WHERE bucket >= $1 AND bucket <= $2 "
            f"GROUP BY bucket, category, source, screen_name, event_ref_id, quiz_profile "
            f"{having_clause}"
            f"ORDER BY bucket ASC, category ASC, source ASC, screen_name ASC, "
            f"event_ref_id ASC, quiz_profile ASC"
        )
        if min_group_size is not None and min_group_size != 10:
            rows = await self._pool.fetch(query, from_dt, to_dt, min_group_size)
        else:
            rows = await self._pool.fetch(query, from_dt, to_dt)
        return [HistoricalMetricRow.from_row(row) for row in rows]
