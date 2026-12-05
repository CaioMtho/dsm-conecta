from __future__ import annotations

import math
from datetime import UTC, datetime, timedelta
from uuid import uuid4

import pytest
from gateway.analytics.engine import (
    ALLOWED_WINDOWS,
    DEFAULT_DEDUP_CAPACITY,
    MAX_RECENT_ALERTS,
    RealtimeAnalyticsEngine,
)
from schemas import EventCategory, EventSource, TelemetryEvent


class FakeClock:
    def __init__(self, start: datetime | None = None) -> None:
        self.current = start or datetime(2026, 11, 22, 18, 0, 0, tzinfo=UTC)

    def __call__(self) -> datetime:
        return self.current

    def advance(self, **kwargs: float) -> datetime:
        self.current = self.current + timedelta(**kwargs)
        return self.current


def make_event(
    *,
    timestamp: datetime,
    category: EventCategory = EventCategory.INTERACAO_TELA,
    source: EventSource = EventSource.APP_MOBILE,
    session_id: str | None = None,
    event_id: str | None = None,
    payload: dict | None = None,
) -> TelemetryEvent:
    return TelemetryEvent(
        schema_version="1.0",
        timestamp=timestamp,
        event_id=event_id or str(uuid4()),
        session_id=session_id or str(uuid4()),
        source=source,
        category=category,
        payload=payload if payload is not None else {},
    )


def test_metrics_exact_counts_for_all_categories():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(clock=clock)

    s1, s2, s3 = str(uuid4()), str(uuid4()), str(uuid4())
    ev_palestra = str(uuid4())
    ev_oficina = str(uuid4())

    events = [
        make_event(
            timestamp=clock.current,
            category=EventCategory.INTERACAO_TELA,
            session_id=s1,
            payload={"screen_name": "/projects"},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.INTERACAO_TELA,
            session_id=s1,
            payload={"screen_name": "/projects"},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.INTERACAO_TELA,
            session_id=s2,
            payload={"screen_name": "/course"},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.INTERACAO_TELA,
            session_id=s2,
            payload={"screen_name": "/about"},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.INTERACAO_TELA,
            session_id=s2,
            payload={"screen_name": "   "},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.PRESENCA_EVENTO,
            session_id=s1,
            payload={"event_id": ev_palestra},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.PRESENCA_EVENTO,
            session_id=s2,
            payload={"event_id": ev_palestra},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.PRESENCA_EVENTO,
            session_id=s3,
            payload={"event_id": ev_oficina},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.PRESENCA_EVENTO,
            session_id=s3,
            payload={"event_id": ""},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.CONTAGEM_ESTANDE,
            source=EventSource.SENSOR_SIMULATOR,
            session_id=s3,
            payload={"visitor_count": 7},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.CONTAGEM_ESTANDE,
            source=EventSource.SENSOR_SIMULATOR,
            session_id=s3,
            payload={"visitor_count": 5},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.CONTAGEM_ESTANDE,
            source=EventSource.SENSOR_SIMULATOR,
            session_id=s3,
            payload={"visitor_count": -3},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.CONTAGEM_ESTANDE,
            source=EventSource.SENSOR_SIMULATOR,
            session_id=s3,
            payload={"visitor_count": True},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.QUESTIONARIO_VOCACIONAL,
            session_id=s1,
            payload={"dominant_profile": "frontend_mobile"},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.QUESTIONARIO_VOCACIONAL,
            session_id=s2,
            payload={"dominant_profile": "backend_dados"},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.QUESTIONARIO_VOCACIONAL,
            session_id=s3,
            payload={"dominant_profile": "backend_dados"},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.QUESTIONARIO_VOCACIONAL,
            session_id=s3,
            payload={"dominant_profile": "fullstack"},
        ),
        make_event(
            timestamp=clock.current,
            category=EventCategory.QUESTIONARIO_VOCACIONAL,
            session_id=s3,
            payload={"dominant_profile": "perfil_invalido"},
        ),
    ]

    for event in events:
        result = engine.ingest(event)
        assert result.accepted is True

    snap = engine.get_snapshot(window="5m")
    assert snap.window == "5m"
    assert snap.generated_at == clock.current
    assert snap.active_visitors == 3
    assert snap.total_events == len(events)
    assert snap.stand_visitor_count == 12
    assert snap.event_checkins == {ev_palestra: 2, ev_oficina: 1}
    assert [item.model_dump() for item in snap.top_contents] == [
        {"screen_name": "/projects", "access_count": 2},
        {"screen_name": "/about", "access_count": 1},
        {"screen_name": "/course", "access_count": 1},
    ]
    assert {k: v.model_dump() for k, v in snap.quiz_distribution.items()} == {
        "frontend_mobile": {"count": 1, "percentage": 25.0},
        "backend_dados": {"count": 2, "percentage": 50.0},
        "infra_iot": {"count": 0, "percentage": 0.0},
        "fullstack": {"count": 1, "percentage": 25.0},
    }


def test_top_contents_limit_and_window_validation():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(clock=clock)

    for idx in range(15):
        engine.ingest(
            make_event(
                timestamp=clock.current,
                category=EventCategory.INTERACAO_TELA,
                payload={"screen_name": f"/screen-{idx:02d}"},
            )
        )

    assert len(engine.get_snapshot(window="5m").top_contents) == 10
    assert len(engine.get_snapshot(window="5m", top_limit=3).top_contents) == 3
    assert len(engine.get_snapshot(window="5m", top_limit=50).top_contents) == 15

    with pytest.raises(ValueError):
        engine.get_snapshot(window="2m")
    with pytest.raises(ValueError):
        engine.get_snapshot(top_limit=0)
    with pytest.raises(ValueError):
        engine.get_snapshot(top_limit=51)


def test_top_limit_rejects_boolean_values():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(clock=clock)

    with pytest.raises(ValueError):
        engine.get_snapshot(top_limit=True)
    with pytest.raises(ValueError):
        engine.get_snapshot(top_limit=False)


def test_empty_snapshot_defaults():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(clock=clock)

    snap = engine.get_snapshot()
    assert snap.window == "5m"
    assert snap.active_visitors == 0
    assert snap.total_events == 0
    assert snap.stand_visitor_count == 0
    assert snap.event_checkins == {}
    assert snap.top_contents == []
    assert all(
        m.count == 0 and m.percentage == 0.0 for m in snap.quiz_distribution.values()
    )
    assert snap.anomaly_status.is_anomaly is False
    assert snap.anomaly_status.z_score == 0.0
    assert snap.recent_alerts == []


def test_precise_window_expiration_for_1m_5m_15m_60m():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(clock=clock)

    t0 = clock.current
    session_t0 = str(uuid4())
    engine.ingest(
        make_event(
            timestamp=t0,
            session_id=session_t0,
            category=EventCategory.CONTAGEM_ESTANDE,
            payload={"visitor_count": 10},
        )
    )

    for window_name, seconds in ALLOWED_WINDOWS.items():
        clock.current = t0 + timedelta(seconds=seconds)
        snap_boundary = engine.get_snapshot(window=window_name)
        assert snap_boundary.total_events == 1, f"{window_name} deve incluir limite exato"
        assert snap_boundary.active_visitors == 1
        assert snap_boundary.stand_visitor_count == 10

        clock.current = t0 + timedelta(seconds=seconds + 1)
        snap_expired = engine.get_snapshot(window=window_name)
        assert snap_expired.total_events == 0, f"{window_name} deve expirar após {seconds}s"
        assert snap_expired.active_visitors == 0
        assert snap_expired.stand_visitor_count == 0


def test_out_of_range_timestamps_discarded_and_skew_tolerated():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(clock=clock)

    too_old = make_event(timestamp=clock.current - timedelta(seconds=3601))
    res_old = engine.ingest(too_old)
    assert res_old.accepted is False
    assert res_old.duplicate is False

    too_future = make_event(timestamp=clock.current + timedelta(seconds=61))
    res_future = engine.ingest(too_future)
    assert res_future.accepted is False
    assert res_future.duplicate is False

    skew_ok = make_event(timestamp=clock.current + timedelta(seconds=60))
    res_skew = engine.ingest(skew_ok)
    assert res_skew.accepted is True

    oldest_ok = make_event(timestamp=clock.current - timedelta(seconds=3600))
    res_oldest = engine.ingest(oldest_ok)
    assert res_oldest.accepted is True

    assert engine.get_snapshot(window="60m").total_events == 2


def test_out_of_order_events_are_pruned_accurately():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(clock=clock)

    t0 = clock.current
    newer = make_event(timestamp=t0)
    older = make_event(timestamp=t0 - timedelta(seconds=3590))
    assert engine.ingest(newer).accepted is True
    assert engine.ingest(older).accepted is True
    assert engine.get_snapshot(window="60m").total_events == 2

    clock.advance(seconds=11)
    snap = engine.get_snapshot(window="60m")
    assert snap.total_events == 1
    assert engine.stored_events_count == 1


def test_anomaly_warmup_suppresses_alerts_before_min_buckets():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(clock=clock, anomaly_min_buckets=6)

    for bucket_idx in range(5):
        for _ in range(2):
            res = engine.ingest(make_event(timestamp=clock.current))
            assert res.alert is None
        clock.advance(seconds=10)

    for _ in range(50):
        res = engine.ingest(make_event(timestamp=clock.current))
        assert res.alert is None

    snap = engine.get_snapshot()
    assert snap.anomaly_status.is_anomaly is False
    assert snap.anomaly_status.z_score == 0.0
    assert snap.recent_alerts == []


def test_anomaly_exact_sma_stddev_zscore_trigger_and_cooldown():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(
        clock=clock,
        anomaly_window="5m",
        anomaly_bucket_seconds=10,
        anomaly_min_buckets=6,
        anomaly_zscore_threshold=2.0,
    )

    baseline = [2, 4, 4, 4, 5, 5]
    for count in baseline:
        for _ in range(count):
            res = engine.ingest(make_event(timestamp=clock.current))
            assert res.alert is None
        clock.advance(seconds=10)

    for _ in range(6):
        res = engine.ingest(make_event(timestamp=clock.current))
        assert res.alert is None

    snap_at_threshold = engine.get_snapshot()
    assert snap_at_threshold.anomaly_status.current_count == 6
    assert snap_at_threshold.anomaly_status.moving_average == pytest.approx(4.0)
    assert snap_at_threshold.anomaly_status.std_dev == pytest.approx(1.0)
    assert snap_at_threshold.anomaly_status.z_score == pytest.approx(2.0)
    assert snap_at_threshold.anomaly_status.threshold == pytest.approx(2.0)
    assert snap_at_threshold.anomaly_status.is_anomaly is False

    trigger_res = engine.ingest(make_event(timestamp=clock.current))
    assert trigger_res.alert is not None
    alert = trigger_res.alert
    assert alert.reason == "zscore_exceeded"
    assert alert.window == "5m"
    assert alert.bucket_size_seconds == 10
    assert alert.current_count == 7
    assert alert.moving_average == pytest.approx(4.0)
    assert alert.std_dev == pytest.approx(1.0)
    assert alert.z_score == pytest.approx(3.0)
    assert alert.threshold == pytest.approx(2.0)
    assert alert.detected_at == clock.current

    cooldown_res = engine.ingest(make_event(timestamp=clock.current))
    assert cooldown_res.accepted is True
    assert cooldown_res.alert is None

    snap_after = engine.get_snapshot()
    assert snap_after.anomaly_status.is_anomaly is True
    assert snap_after.anomaly_status.z_score == pytest.approx(4.0)
    assert snap_after.anomaly_status.threshold == pytest.approx(alert.threshold)
    assert len(snap_after.recent_alerts) == 1
    assert snap_after.recent_alerts[0].alert_id == alert.alert_id


def test_anomaly_non_unit_sigma_manual_verification():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(clock=clock)

    for count in [1, 3, 5, 7, 9, 11]:
        for _ in range(count):
            engine.ingest(make_event(timestamp=clock.current))
        clock.advance(seconds=10)

    expected_mu = 6.0
    expected_sigma = math.sqrt(70 / 6)

    for _ in range(15):
        engine.ingest(make_event(timestamp=clock.current))

    snap = engine.get_snapshot()
    expected_z = (15 - expected_mu) / expected_sigma
    assert snap.anomaly_status.moving_average == pytest.approx(expected_mu)
    assert snap.anomaly_status.std_dev == pytest.approx(expected_sigma)
    assert snap.anomaly_status.z_score == pytest.approx(expected_z)
    assert snap.anomaly_status.is_anomaly is True


def test_anomaly_empty_buckets_after_first_event_count_as_zeros():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(clock=clock)

    engine.ingest(make_event(timestamp=clock.current))
    clock.advance(seconds=60)

    snap = engine.get_snapshot()
    assert snap.anomaly_status.moving_average == pytest.approx(1 / 6)
    assert snap.anomaly_status.std_dev == pytest.approx(math.sqrt(5 / 36))
    assert snap.anomaly_status.is_anomaly is False


def test_anomaly_spike_from_zero_baseline_and_cooldown():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(
        clock=clock,
        anomaly_window="5m",
        anomaly_bucket_seconds=10,
        anomaly_zero_baseline_min_count=10,
    )

    engine.ingest(make_event(timestamp=clock.current))
    clock.advance(seconds=300)

    for _ in range(9):
        res = engine.ingest(make_event(timestamp=clock.current))
        assert res.alert is None

    assert engine.get_snapshot().anomaly_status.threshold == pytest.approx(2.0)

    res_10 = engine.ingest(make_event(timestamp=clock.current))
    assert res_10.alert is not None
    assert res_10.alert.reason == "spike_from_zero_baseline"
    assert res_10.alert.z_score is None
    assert res_10.alert.moving_average == 0.0
    assert res_10.alert.std_dev == 0.0
    assert res_10.alert.current_count == 10
    assert res_10.alert.threshold == pytest.approx(10.0)

    snap_spike = engine.get_snapshot()
    assert snap_spike.anomaly_status.is_anomaly is True
    assert snap_spike.anomaly_status.threshold == pytest.approx(res_10.alert.threshold)

    res_11 = engine.ingest(make_event(timestamp=clock.current))
    assert res_11.alert is None


def test_anomaly_flat_baseline_spike_and_cooldown():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(
        clock=clock,
        anomaly_min_buckets=6,
        anomaly_flat_multiplier=2.0,
    )

    for _ in range(6):
        for _ in range(3):
            assert engine.ingest(make_event(timestamp=clock.current)).alert is None
        clock.advance(seconds=10)

    for _ in range(6):
        assert engine.ingest(make_event(timestamp=clock.current)).alert is None

    res_7 = engine.ingest(make_event(timestamp=clock.current))
    assert res_7.alert is not None
    assert res_7.alert.reason == "flat_baseline_spike"
    assert res_7.alert.z_score is None
    assert res_7.alert.moving_average == pytest.approx(3.0)
    assert res_7.alert.std_dev == 0.0
    assert res_7.alert.current_count == 7

    assert engine.ingest(make_event(timestamp=clock.current)).alert is None


def test_recent_alerts_circular_buffer_keeps_last_50():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(
        clock=clock,
        anomaly_window="5m",
        anomaly_bucket_seconds=10,
        anomaly_min_buckets=6,
        anomaly_zero_baseline_min_count=10,
    )

    engine.ingest(make_event(timestamp=clock.current))

    emitted_ids: list[str] = []
    for _ in range(MAX_RECENT_ALERTS + 5):
        clock.advance(seconds=300)
        alert_id = None
        for _ in range(10):
            res = engine.ingest(make_event(timestamp=clock.current))
            if res.alert is not None:
                alert_id = res.alert.alert_id
        assert alert_id is not None
        emitted_ids.append(alert_id)

    snap = engine.get_snapshot()
    assert len(snap.recent_alerts) == MAX_RECENT_ALERTS
    assert [a.alert_id for a in snap.recent_alerts] == emitted_ids[-MAX_RECENT_ALERTS:]


def test_lru_deduplication_ignores_repeated_event_id_and_evicts_oldest():
    clock = FakeClock()
    default_engine = RealtimeAnalyticsEngine(clock=clock)
    assert default_engine.dedup_max_size == DEFAULT_DEDUP_CAPACITY == 10_000

    engine = RealtimeAnalyticsEngine(clock=clock, dedup_max_size=3)
    id1, id2, id3, id4 = str(uuid4()), str(uuid4()), str(uuid4()), str(uuid4())

    assert engine.ingest(make_event(timestamp=clock.current, event_id=id1)).accepted is True
    assert engine.ingest(make_event(timestamp=clock.current, event_id=id2)).accepted is True
    assert engine.ingest(make_event(timestamp=clock.current, event_id=id3)).accepted is True

    dup = engine.ingest(make_event(timestamp=clock.current, event_id=id1))
    assert dup.accepted is False
    assert dup.duplicate is True
    assert engine.get_snapshot().total_events == 3

    assert engine.ingest(make_event(timestamp=clock.current, event_id=id4)).accepted is True
    assert engine.get_snapshot().total_events == 4

    still_dup = engine.ingest(make_event(timestamp=clock.current, event_id=id1))
    assert still_dup.accepted is False
    assert still_dup.duplicate is True

    evicted_reaccepted = engine.ingest(make_event(timestamp=clock.current, event_id=id2))
    assert evicted_reaccepted.accepted is True
    assert engine.get_snapshot().total_events == 5


@pytest.mark.parametrize(
    "kwargs",
    [
        {"anomaly_window": "2m"},
        {"anomaly_bucket_seconds": 0},
        {"anomaly_window": "1m", "anomaly_bucket_seconds": 40},
        {"anomaly_window": "1m", "anomaly_bucket_seconds": 10, "anomaly_min_buckets": 6},
        {"anomaly_min_buckets": 0},
        {"anomaly_zscore_threshold": 0},
        {"anomaly_zero_baseline_min_count": 0},
        {"anomaly_flat_multiplier": 0},
        {"dedup_max_size": 0},
    ],
)
def test_engine_rejects_invalid_configuration(kwargs: dict):
    with pytest.raises(ValueError):
        RealtimeAnalyticsEngine(**kwargs)


def test_engine_accepts_anomaly_min_buckets_at_exact_boundary():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(
        clock=clock,
        anomaly_window="1m",
        anomaly_bucket_seconds=10,
        anomaly_min_buckets=5,
    )
    snap = engine.get_snapshot(window="1m")
    assert snap.anomaly_status.is_anomaly is False


def test_engine_handles_naive_clock_and_default_clock():
    def naive_clock() -> datetime:
        return datetime(2026, 11, 22, 18, 0, 0)  # noqa: DTZ001

    engine_naive = RealtimeAnalyticsEngine(clock=naive_clock)
    snap_naive = engine_naive.get_snapshot()
    assert snap_naive.generated_at.tzinfo == UTC

    engine_default = RealtimeAnalyticsEngine()
    assert engine_default.get_snapshot().generated_at.tzinfo == UTC
    assert engine_default.recent_alerts == []


def test_anomaly_flat_baseline_threshold_symmetry_with_distinct_multiplier():
    clock = FakeClock()
    engine = RealtimeAnalyticsEngine(
        clock=clock,
        anomaly_min_buckets=6,
        anomaly_zscore_threshold=2.0,
        anomaly_flat_multiplier=3.5,
    )

    assert engine.get_snapshot().anomaly_status.threshold == pytest.approx(2.0)

    for _ in range(6):
        for _ in range(2):
            assert engine.ingest(make_event(timestamp=clock.current)).alert is None
        clock.advance(seconds=10)

    for _ in range(7):
        assert engine.ingest(make_event(timestamp=clock.current)).alert is None

    assert engine.get_snapshot().anomaly_status.threshold == pytest.approx(2.0)

    res_8 = engine.ingest(make_event(timestamp=clock.current))
    assert res_8.alert is not None
    assert res_8.alert.reason == "flat_baseline_spike"
    assert res_8.alert.threshold == pytest.approx(3.5)

    snap = engine.get_snapshot()
    assert snap.anomaly_status.is_anomaly is True
    assert snap.anomaly_status.threshold == pytest.approx(res_8.alert.threshold)
    assert snap.anomaly_status.threshold == pytest.approx(3.5)
