from __future__ import annotations

import csv
import io
from collections.abc import AsyncIterator, Callable
from datetime import UTC, datetime, timedelta

from gateway.errors import AppError
from gateway.repositories.metrics_repo import (
    Granularity,
    HistoricalMetricRow,
    MetricsRepositoryProtocol,
)
from gateway.schemas.metrics import (
    ExportMetricsJsonResponse,
    HistoricalMetricItem,
    HistoricalMetricsResponse,
    PrivacyPolicyMetadata,
    PublicMetricsResponse,
)

MAX_HOUR_RANGE = timedelta(days=90)
MAX_DAY_RANGE = timedelta(days=365 * 5)
PUBLIC_MIN_GROUP_SIZE = 10

CSV_EXPORT_HEADERS = (
    "bucket",
    "category",
    "source",
    "screen_name",
    "event_ref_id",
    "quiz_profile",
    "event_count",
    "visitor_count_sum",
    "avg_duration_seconds",
)
_CSV_FORMULA_PREFIXES = ("=", "+", "-", "@", "\t", "\r")


def _sanitize_csv_cell(value: str) -> str:
    if value.startswith(_CSV_FORMULA_PREFIXES) or value.lstrip(" ").startswith(
        _CSV_FORMULA_PREFIXES
    ):
        return f"'{value}"
    return value


async def _iter_csv_chunks(items: list[HistoricalMetricItem]) -> AsyncIterator[str]:
    buf = io.StringIO()
    writer = csv.writer(buf, lineterminator="\n")

    def _format_row(row_values: tuple[object, ...] | list[object]) -> str:
        buf.seek(0)
        buf.truncate(0)
        writer.writerow(row_values)
        return buf.getvalue()

    yield _format_row(CSV_EXPORT_HEADERS)
    for item in items:
        yield _format_row(
            [
                item.bucket.isoformat(),
                _sanitize_csv_cell(item.category),
                _sanitize_csv_cell(item.source),
                _sanitize_csv_cell(item.screen_name),
                _sanitize_csv_cell(item.event_ref_id),
                _sanitize_csv_cell(item.quiz_profile),
                item.event_count,
                item.visitor_count_sum,
                "" if item.avg_duration_seconds is None else item.avg_duration_seconds,
            ]
        )


def default_utc_clock() -> datetime:
    return datetime.now(UTC)


def _normalize_utc(value: datetime) -> datetime:
    if value.tzinfo is None or value.utcoffset() is None:
        return value.replace(tzinfo=UTC)
    return value.astimezone(UTC)


def _to_item(row: HistoricalMetricRow) -> HistoricalMetricItem:
    return HistoricalMetricItem(
        bucket=_normalize_utc(row.bucket),
        category=row.category,
        source=row.source,
        screen_name=row.screen_name,
        event_ref_id=row.event_ref_id,
        quiz_profile=row.quiz_profile,
        event_count=row.event_count,
        visitor_count_sum=row.visitor_count_sum,
        avg_duration_seconds=row.avg_duration_seconds,
    )


class MetricsService:
    def __init__(
        self,
        *,
        repo: MetricsRepositoryProtocol,
        clock: Callable[[], datetime] = default_utc_clock,
    ) -> None:
        self._repo = repo
        self._clock = clock

    def resolve_range(
        self,
        *,
        granularity: Granularity,
        from_dt: datetime | None,
        to_dt: datetime | None,
    ) -> tuple[datetime, datetime]:
        now = _normalize_utc(self._clock())
        resolved_to = _normalize_utc(to_dt) if to_dt is not None else now
        if from_dt is not None:
            resolved_from = _normalize_utc(from_dt)
        elif granularity == "hour":
            resolved_from = resolved_to - timedelta(hours=24)
        else:
            resolved_from = resolved_to - timedelta(days=30)

        if resolved_from >= resolved_to:
            raise AppError(
                status_code=422,
                code="validation_error",
                message="O parâmetro 'from' deve ser estritamente anterior a 'to'.",
            )

        max_span = MAX_HOUR_RANGE if granularity == "hour" else MAX_DAY_RANGE
        if (resolved_to - resolved_from) > max_span:
            limit_label = "90 dias" if granularity == "hour" else "5 anos"
            raise AppError(
                status_code=422,
                code="validation_error",
                message=f"Intervalo máximo para granularity={granularity!r} é de {limit_label}.",
            )

        return resolved_from, resolved_to

    async def get_historical(
        self,
        *,
        granularity: Granularity,
        from_dt: datetime | None,
        to_dt: datetime | None,
        category: str | None = None,
        source: str | None = None,
    ) -> HistoricalMetricsResponse:
        resolved_from, resolved_to = self.resolve_range(
            granularity=granularity,
            from_dt=from_dt,
            to_dt=to_dt,
        )
        rows = await self._repo.query_historical_metrics(
            granularity=granularity,
            from_dt=resolved_from,
            to_dt=resolved_to,
            category=category,
            source=source,
        )
        return HistoricalMetricsResponse(
            granularity=granularity,
            from_dt=resolved_from,
            to_dt=resolved_to,
            category=category,
            source=source,
            items=[_to_item(r) for r in rows],
        )

    async def get_public(
        self,
        *,
        granularity: Granularity,
        from_dt: datetime | None,
        to_dt: datetime | None,
    ) -> PublicMetricsResponse:
        resolved_from, resolved_to = self.resolve_range(
            granularity=granularity,
            from_dt=from_dt,
            to_dt=to_dt,
        )
        rows = await self._repo.query_aggregated_metrics(
            granularity=granularity,
            from_dt=resolved_from,
            to_dt=resolved_to,
            min_group_size=PUBLIC_MIN_GROUP_SIZE,
        )
        return PublicMetricsResponse(
            granularity=granularity,
            from_dt=resolved_from,
            to_dt=resolved_to,
            privacy_policy=PrivacyPolicyMetadata(
                min_group_size=PUBLIC_MIN_GROUP_SIZE,
                anonymized=True,
            ),
            items=[_to_item(r) for r in rows],
        )

    async def _fetch_export_rows(
        self,
        *,
        granularity: Granularity,
        from_dt: datetime | None,
        to_dt: datetime | None,
        public_only: bool,
    ) -> tuple[datetime, datetime, list[HistoricalMetricItem]]:
        resolved_from, resolved_to = self.resolve_range(
            granularity=granularity,
            from_dt=from_dt,
            to_dt=to_dt,
        )
        rows = await self._repo.query_aggregated_metrics(
            granularity=granularity,
            from_dt=resolved_from,
            to_dt=resolved_to,
            min_group_size=PUBLIC_MIN_GROUP_SIZE if public_only else None,
        )
        return resolved_from, resolved_to, [_to_item(r) for r in rows]

    async def stream_export_csv(
        self,
        *,
        granularity: Granularity,
        from_dt: datetime | None,
        to_dt: datetime | None,
        public_only: bool,
    ) -> AsyncIterator[str]:
        # A consulta roda antes do primeiro byte para que erros de validação virem 4xx e não falhas pós-headers.
        _, _, items = await self._fetch_export_rows(
            granularity=granularity,
            from_dt=from_dt,
            to_dt=to_dt,
            public_only=public_only,
        )
        return _iter_csv_chunks(items)

    async def export_csv(
        self,
        *,
        granularity: Granularity,
        from_dt: datetime | None,
        to_dt: datetime | None,
        public_only: bool,
    ) -> str:
        stream = await self.stream_export_csv(
            granularity=granularity,
            from_dt=from_dt,
            to_dt=to_dt,
            public_only=public_only,
        )
        return "".join([chunk async for chunk in stream])

    async def export_json(
        self,
        *,
        granularity: Granularity,
        from_dt: datetime | None,
        to_dt: datetime | None,
        public_only: bool,
    ) -> ExportMetricsJsonResponse:
        resolved_from, resolved_to, items = await self._fetch_export_rows(
            granularity=granularity,
            from_dt=from_dt,
            to_dt=to_dt,
            public_only=public_only,
        )
        return ExportMetricsJsonResponse(
            granularity=granularity,
            from_dt=resolved_from,
            to_dt=resolved_to,
            public_only=public_only,
            privacy_policy=PrivacyPolicyMetadata(
                min_group_size=PUBLIC_MIN_GROUP_SIZE,
                anonymized=public_only,
            ),
            items=items,
        )
