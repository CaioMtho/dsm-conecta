from __future__ import annotations

import heapq
import math
from collections import Counter, OrderedDict, deque
from collections.abc import Callable
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from uuid import uuid4

from schemas import EventCategory, TelemetryEvent

from gateway.analytics.models import (
    AnomalyAlert,
    AnomalyReason,
    AnomalyStatus,
    IngestResult,
    QuizProfileMetric,
    RealtimeSnapshot,
    TopContentItem,
)

ALLOWED_WINDOWS: dict[str, int] = {
    "1m": 60,
    "5m": 300,
    "15m": 900,
    "60m": 3600,
}
DEFAULT_WINDOW = "5m"
MAX_RETENTION_SECONDS = 3600
MAX_FUTURE_SKEW_SECONDS = 60
VALID_QUIZ_PROFILES: tuple[str, ...] = (
    "frontend_mobile",
    "backend_dados",
    "infra_iot",
    "fullstack",
)
_VALID_QUIZ_PROFILE_SET = frozenset(VALID_QUIZ_PROFILES)
DEFAULT_TOP_LIMIT = 10
MAX_TOP_LIMIT = 50
MAX_RECENT_ALERTS = 50
DEFAULT_DEDUP_CAPACITY = 10_000


def _default_clock() -> datetime:
    return datetime.now(UTC)


def _normalize_utc(value: datetime) -> datetime:
    if value.tzinfo is None or value.utcoffset() is None:
        return value.replace(tzinfo=UTC)
    return value.astimezone(UTC)


@dataclass(slots=True, frozen=True)
class _StoredEvent:
    ts_epoch: float
    session_id: str
    category: EventCategory
    event_ref_id: str | None = None
    visitor_count: int | None = None
    screen_name: str | None = None
    dominant_profile: str | None = None


def _extract_stored_event(event: TelemetryEvent, ts_utc: datetime) -> _StoredEvent:
    payload = event.payload
    event_ref_id: str | None = None
    visitor_count: int | None = None
    screen_name: str | None = None
    dominant_profile: str | None = None

    if event.category == EventCategory.PRESENCA_EVENTO:
        raw_ref = payload.get("event_id")
        if isinstance(raw_ref, str) and raw_ref.strip():
            event_ref_id = raw_ref.strip()
    elif event.category == EventCategory.CONTAGEM_ESTANDE:
        raw_count = payload.get("visitor_count")
        if isinstance(raw_count, int) and not isinstance(raw_count, bool) and raw_count >= 0:
            visitor_count = raw_count
    elif event.category == EventCategory.INTERACAO_TELA:
        raw_screen = payload.get("screen_name")
        if isinstance(raw_screen, str) and raw_screen.strip():
            screen_name = raw_screen.strip()
    elif event.category == EventCategory.QUESTIONARIO_VOCACIONAL:
        raw_profile = payload.get("dominant_profile")
        if isinstance(raw_profile, str) and raw_profile in _VALID_QUIZ_PROFILE_SET:
            dominant_profile = raw_profile

    return _StoredEvent(
        ts_epoch=ts_utc.timestamp(),
        session_id=event.session_id,
        category=event.category,
        event_ref_id=event_ref_id,
        visitor_count=visitor_count,
        screen_name=screen_name,
        dominant_profile=dominant_profile,
    )


class RealtimeAnalyticsEngine:
    def __init__(
        self,
        *,
        clock: Callable[[], datetime] = _default_clock,
        anomaly_window: str = DEFAULT_WINDOW,
        anomaly_bucket_seconds: int = 10,
        anomaly_min_buckets: int = 6,
        anomaly_zscore_threshold: float = 2.0,
        anomaly_zero_baseline_min_count: int = 10,
        anomaly_flat_multiplier: float = 2.0,
        dedup_max_size: int = DEFAULT_DEDUP_CAPACITY,
    ) -> None:
        if anomaly_window not in ALLOWED_WINDOWS:
            raise ValueError(
                f"Janela de anomalia inválida: {anomaly_window!r}. "
                f"Use uma de {tuple(ALLOWED_WINDOWS)}."
            )
        if anomaly_bucket_seconds <= 0:
            raise ValueError("anomaly_bucket_seconds deve ser maior que zero.")
        anomaly_window_seconds = ALLOWED_WINDOWS[anomaly_window]
        total_buckets = anomaly_window_seconds // anomaly_bucket_seconds
        if total_buckets < 2:
            raise ValueError(
                "anomaly_bucket_seconds deve permitir ao menos 2 buckets na janela."
            )
        if anomaly_min_buckets < 1:
            raise ValueError("anomaly_min_buckets deve ser >= 1.")
        max_baseline_buckets = total_buckets - 1
        if anomaly_min_buckets > max_baseline_buckets:
            raise ValueError(
                f"anomaly_min_buckets ({anomaly_min_buckets}) deve ser <= "
                f"{max_baseline_buckets} para anomaly_window={anomaly_window!r} "
                f"e anomaly_bucket_seconds={anomaly_bucket_seconds}."
            )
        if anomaly_zscore_threshold <= 0:
            raise ValueError("anomaly_zscore_threshold deve ser > 0.")
        if anomaly_zero_baseline_min_count < 1:
            raise ValueError("anomaly_zero_baseline_min_count deve ser >= 1.")
        if anomaly_flat_multiplier <= 0:
            raise ValueError("anomaly_flat_multiplier deve ser > 0.")
        if dedup_max_size < 1:
            raise ValueError("dedup_max_size deve ser >= 1.")

        self._clock = clock
        self._anomaly_window = anomaly_window
        self._anomaly_window_seconds = anomaly_window_seconds
        self._anomaly_bucket_seconds = anomaly_bucket_seconds
        self._max_baseline_buckets = max_baseline_buckets
        self._anomaly_min_buckets = anomaly_min_buckets
        self._anomaly_zscore_threshold = anomaly_zscore_threshold
        self._anomaly_zero_baseline_min_count = anomaly_zero_baseline_min_count
        self._anomaly_flat_multiplier = anomaly_flat_multiplier
        self._dedup_max_size = dedup_max_size

        # Min-heap ordenado por timestamp para poda O(log n) mesmo com eventos fora de ordem.
        self._events_heap: list[tuple[float, int, _StoredEvent]] = []
        self._seq = 0
        self._seen_event_ids: OrderedDict[str, None] = OrderedDict()
        self._bucket_counts: dict[int, int] = {}
        self._first_event_bucket: int | None = None
        self._alerted_buckets: set[int] = set()
        self._recent_alerts: deque[AnomalyAlert] = deque(maxlen=MAX_RECENT_ALERTS)

    @property
    def dedup_max_size(self) -> int:
        return self._dedup_max_size

    @property
    def stored_events_count(self) -> int:
        return len(self._events_heap)

    @property
    def recent_alerts(self) -> list[AnomalyAlert]:
        return list(self._recent_alerts)

    def _now(self) -> datetime:
        return _normalize_utc(self._clock())

    def _bucket_for_epoch(self, ts_epoch: float) -> int:
        return int(ts_epoch) // self._anomaly_bucket_seconds

    def _prune(self, now: datetime) -> None:
        retention_cutoff = (now - timedelta(seconds=MAX_RETENTION_SECONDS)).timestamp()
        while self._events_heap and self._events_heap[0][0] < retention_cutoff:
            heapq.heappop(self._events_heap)

        min_bucket = self._bucket_for_epoch(retention_cutoff)
        expired_buckets = [b for b in self._bucket_counts if b < min_bucket]
        for b in expired_buckets:
            del self._bucket_counts[b]

        expired_alerts = [b for b in self._alerted_buckets if b < min_bucket]
        for b in expired_alerts:
            self._alerted_buckets.discard(b)

    def _check_and_record_dedup(self, event_id: str) -> bool:
        if event_id in self._seen_event_ids:
            self._seen_event_ids.move_to_end(event_id)
            return True
        self._seen_event_ids[event_id] = None
        if len(self._seen_event_ids) > self._dedup_max_size:
            self._seen_event_ids.popitem(last=False)
        return False

    def ingest(self, event: TelemetryEvent) -> IngestResult:
        now = self._now()
        self._prune(now)

        event_ts = _normalize_utc(event.timestamp)
        if event_ts < now - timedelta(seconds=MAX_RETENTION_SECONDS):
            return IngestResult(accepted=False, discard_reason="timestamp_too_old")
        if event_ts > now + timedelta(seconds=MAX_FUTURE_SKEW_SECONDS):
            return IngestResult(accepted=False, discard_reason="timestamp_in_future")

        if self._check_and_record_dedup(event.event_id):
            return IngestResult(
                accepted=False,
                duplicate=True,
                discard_reason="duplicate_event_id",
            )

        stored = _extract_stored_event(event, event_ts)
        self._seq += 1
        heapq.heappush(self._events_heap, (stored.ts_epoch, self._seq, stored))

        event_bucket = self._bucket_for_epoch(stored.ts_epoch)
        self._bucket_counts[event_bucket] = self._bucket_counts.get(event_bucket, 0) + 1
        if self._first_event_bucket is None or event_bucket < self._first_event_bucket:
            self._first_event_bucket = event_bucket

        status, reason, alert_threshold, current_bucket = self._evaluate_anomaly(now)
        alert: AnomalyAlert | None = None
        if (
            status.is_anomaly
            and reason is not None
            and current_bucket not in self._alerted_buckets
        ):
            self._alerted_buckets.add(current_bucket)
            alert = AnomalyAlert(
                alert_id=str(uuid4()),
                detected_at=now,
                window=self._anomaly_window,
                bucket_size_seconds=self._anomaly_bucket_seconds,
                current_count=status.current_count,
                moving_average=status.moving_average,
                std_dev=status.std_dev,
                z_score=status.z_score,
                threshold=alert_threshold,
                reason=reason,
            )
            self._recent_alerts.append(alert)

        return IngestResult(accepted=True, alert=alert)

    def _evaluate_anomaly(
        self, now: datetime
    ) -> tuple[AnomalyStatus, AnomalyReason | None, float, int]:
        current_bucket = self._bucket_for_epoch(now.timestamp())
        x_curr = self._bucket_counts.get(current_bucket, 0)

        if self._first_event_bucket is None:
            baseline_counts: list[int] = []
        else:
            window_start_bucket = current_bucket - self._max_baseline_buckets
            start_bucket = max(self._first_event_bucket, window_start_bucket)
            baseline_counts = [
                self._bucket_counts.get(b, 0)
                for b in range(start_bucket, current_bucket)
            ]

        n = len(baseline_counts)
        if n < self._anomaly_min_buckets:
            mu = (sum(baseline_counts) / n) if n > 0 else 0.0
            sigma = (
                math.sqrt(sum((x - mu) ** 2 for x in baseline_counts) / n)
                if n > 0
                else 0.0
            )
            status = AnomalyStatus(
                bucket_size_seconds=self._anomaly_bucket_seconds,
                current_count=x_curr,
                moving_average=mu,
                std_dev=sigma,
                z_score=0.0,
                threshold=self._anomaly_zscore_threshold,
                is_anomaly=False,
            )
            return status, None, self._anomaly_zscore_threshold, current_bucket

        mu = sum(baseline_counts) / n
        sigma = math.sqrt(sum((x - mu) ** 2 for x in baseline_counts) / n)

        is_anomaly = False
        reason: AnomalyReason | None = None
        z_score: float | None
        alert_threshold = self._anomaly_zscore_threshold

        if sigma > 0:
            z_score = (x_curr - mu) / sigma
            if z_score > self._anomaly_zscore_threshold:
                is_anomaly = True
                reason = "zscore_exceeded"
        elif mu == 0:
            if x_curr >= self._anomaly_zero_baseline_min_count:
                is_anomaly = True
                reason = "spike_from_zero_baseline"
                z_score = None
                alert_threshold = float(self._anomaly_zero_baseline_min_count)
            else:
                z_score = 0.0 if x_curr == 0 else None
        else:
            if x_curr > mu * self._anomaly_flat_multiplier:
                is_anomaly = True
                reason = "flat_baseline_spike"
                z_score = None
                alert_threshold = self._anomaly_flat_multiplier
            else:
                z_score = 0.0 if x_curr == mu else None

        status = AnomalyStatus(
            bucket_size_seconds=self._anomaly_bucket_seconds,
            current_count=x_curr,
            moving_average=mu,
            std_dev=sigma,
            z_score=z_score,
            threshold=self._anomaly_zscore_threshold,
            is_anomaly=is_anomaly,
        )
        return status, reason, alert_threshold, current_bucket

    def get_snapshot(
        self,
        window: str = DEFAULT_WINDOW,
        *,
        top_limit: int = DEFAULT_TOP_LIMIT,
    ) -> RealtimeSnapshot:
        if window not in ALLOWED_WINDOWS:
            raise ValueError(
                f"Janela inválida: {window!r}. Use uma de {tuple(ALLOWED_WINDOWS)}."
            )
        if (
            isinstance(top_limit, bool)
            or not isinstance(top_limit, int)
            or not (1 <= top_limit <= MAX_TOP_LIMIT)
        ):
            raise ValueError(
                f"top_limit deve ser um inteiro entre 1 e {MAX_TOP_LIMIT}."
            )

        now = self._now()
        self._prune(now)

        window_cutoff = (now - timedelta(seconds=ALLOWED_WINDOWS[window])).timestamp()

        sessions: set[str] = set()
        total_events = 0
        stand_visitor_count = 0
        event_checkins: Counter[str] = Counter()
        screen_counts: Counter[str] = Counter()
        quiz_counts: Counter[str] = Counter()

        for ts_epoch, _, stored in self._events_heap:
            if ts_epoch < window_cutoff:
                continue
            total_events += 1
            sessions.add(stored.session_id)
            if stored.event_ref_id is not None:
                event_checkins[stored.event_ref_id] += 1
            elif stored.visitor_count is not None:
                stand_visitor_count += stored.visitor_count
            elif stored.screen_name is not None:
                screen_counts[stored.screen_name] += 1
            elif stored.dominant_profile is not None:
                quiz_counts[stored.dominant_profile] += 1

        ranked_screens = sorted(
            screen_counts.items(),
            key=lambda item: (-item[1], item[0]),
        )[:top_limit]
        top_contents = [
            TopContentItem(screen_name=name, access_count=count)
            for name, count in ranked_screens
        ]

        total_quiz = sum(quiz_counts.values())
        quiz_distribution = {
            profile: QuizProfileMetric(
                count=quiz_counts.get(profile, 0),
                percentage=(
                    round((quiz_counts.get(profile, 0) / total_quiz) * 100.0, 2)
                    if total_quiz > 0
                    else 0.0
                ),
            )
            for profile in VALID_QUIZ_PROFILES
        }

        anomaly_status, _, _, _ = self._evaluate_anomaly(now)

        return RealtimeSnapshot(
            window=window,
            generated_at=now,
            active_visitors=len(sessions),
            total_events=total_events,
            stand_visitor_count=stand_visitor_count,
            event_checkins=dict(event_checkins),
            top_contents=top_contents,
            quiz_distribution=quiz_distribution,
            anomaly_status=anomaly_status,
            recent_alerts=list(self._recent_alerts),
        )
