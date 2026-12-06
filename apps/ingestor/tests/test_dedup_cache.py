import math
from datetime import UTC, datetime, timedelta, timezone

import pytest
from ingestor.dedup_cache import SlidingWindowDeduplicationCache, make_dedup_key
from schemas import EventCategory, EventSource, TelemetryEvent

VALID_EVENT_ID_1 = "550e8400-e29b-41d4-a716-446655440001"
VALID_EVENT_ID_2 = "550e8400-e29b-41d4-a716-446655440002"
VALID_SESSION_ID = "6ba7b810-9dad-11d1-80b4-00c04fd430c8"


class _FakeClock:
    def __init__(self, initial: float = 100.0) -> None:
        self.now = initial

    def __call__(self) -> float:
        return self.now

    def advance(self, seconds: float) -> None:
        self.now += seconds


def test_cache_add_and_contains_basic():
    cache = SlidingWindowDeduplicationCache(max_size=10, ttl_seconds=60.0)

    assert cache.contains("missing-key") is False
    cache.add("key-1")

    assert cache.contains("key-1") is True
    assert cache.contains("key-2") is False
    assert len(cache) == 1


def test_cache_ttl_expiration_with_injectable_clock():
    clock = _FakeClock(initial=1000.0)
    cache = SlidingWindowDeduplicationCache(max_size=10, ttl_seconds=30.0, clock=clock)

    cache.add("evt-1")
    clock.advance(29.999)
    assert cache.contains("evt-1") is True
    assert len(cache) == 1

    clock.advance(0.001)
    assert cache.contains("evt-1") is False
    assert len(cache) == 0


def test_cache_sliding_window_lru_eviction():
    clock = _FakeClock()
    cache = SlidingWindowDeduplicationCache(max_size=2, ttl_seconds=60.0, clock=clock)

    cache.add("A")
    cache.add("B")
    assert cache.contains("A") is True

    cache.add("C")

    assert cache.contains("B") is False
    assert cache.contains("A") is True
    assert cache.contains("C") is True
    assert len(cache) == 2
    assert cache.evictions == 1


def test_cache_disabled_when_max_size_is_zero():
    cache = SlidingWindowDeduplicationCache(max_size=0, ttl_seconds=60.0)

    cache.add("A")

    assert cache.contains("A") is False
    assert len(cache) == 0
    assert cache.hits == 0
    assert cache.evictions == 0


def test_cache_purge_expired_removes_all_expired_and_returns_count():
    clock = _FakeClock(initial=50.0)
    cache = SlidingWindowDeduplicationCache(max_size=10, ttl_seconds=10.0, clock=clock)

    cache.add("old-1")
    cache.add("old-2")
    clock.advance(6.0)
    cache.add("fresh-1")

    clock.advance(4.0)
    removed = cache.purge_expired()

    assert removed == 2
    assert len(cache) == 1
    assert cache.contains("fresh-1") is True
    assert cache.contains("old-1") is False
    assert cache.contains("old-2") is False


@pytest.mark.parametrize(
    ("max_size", "ttl_seconds"),
    [
        (-1, 10.0),
        (-100, 1.0),
        (10, 0.0),
        (10, -5.0),
        (10, math.nan),
        (10, math.inf),
        (10, -math.inf),
    ],
)
def test_cache_rejects_invalid_parameters(max_size: int, ttl_seconds: float):
    with pytest.raises(ValueError):
        SlidingWindowDeduplicationCache(max_size=max_size, ttl_seconds=ttl_seconds)


def test_make_dedup_key_normalizes_timezone_and_distinguishes_timestamps():
    utc_event = TelemetryEvent.model_validate(
        {
            "schema_version": "1.0",
            "timestamp": "2026-11-21T18:00:00Z",
            "event_id": VALID_EVENT_ID_1,
            "session_id": VALID_SESSION_ID,
            "source": "app_mobile",
            "category": "interacao_tela",
            "payload": {"screen_name": "home"},
        }
    )
    offset_event = TelemetryEvent.model_validate(
        {
            "schema_version": "1.0",
            "timestamp": "2026-11-21T15:00:00-03:00",
            "event_id": VALID_EVENT_ID_1,
            "session_id": VALID_SESSION_ID,
            "source": "app_mobile",
            "category": "interacao_tela",
            "payload": {"screen_name": "home"},
        }
    )
    raw_offset_event = TelemetryEvent.model_construct(
        schema_version="1.0",
        timestamp=datetime(2026, 11, 21, 15, 0, 0, tzinfo=timezone(timedelta(hours=-3))),
        event_id=VALID_EVENT_ID_1,
        session_id=VALID_SESSION_ID,
        source=EventSource.APP_MOBILE,
        category=EventCategory.INTERACAO_TELA,
        payload={"screen_name": "home"},
    )
    different_ts_same_id = TelemetryEvent.model_validate(
        {
            "schema_version": "1.0",
            "timestamp": "2026-11-21T18:00:01Z",
            "event_id": VALID_EVENT_ID_1,
            "session_id": VALID_SESSION_ID,
            "source": "app_mobile",
            "category": "interacao_tela",
            "payload": {"screen_name": "home"},
        }
    )
    different_id_same_ts = TelemetryEvent(
        schema_version="1.0",
        timestamp=datetime(2026, 11, 21, 18, 0, 0, tzinfo=UTC),
        event_id=VALID_EVENT_ID_2,
        session_id=VALID_SESSION_ID,
        source=EventSource.APP_MOBILE,
        category=EventCategory.INTERACAO_TELA,
        payload={"screen_name": "home"},
    )

    assert (
        make_dedup_key(utc_event)
        == make_dedup_key(offset_event)
        == make_dedup_key(raw_offset_event)
    )
    assert make_dedup_key(utc_event) != make_dedup_key(different_ts_same_id)
    assert make_dedup_key(utc_event) != make_dedup_key(different_id_same_ts)


def test_cache_counters_track_hits_misses_and_evictions():
    clock = _FakeClock(initial=10.0)
    cache = SlidingWindowDeduplicationCache(max_size=2, ttl_seconds=15.0, clock=clock)

    assert cache.contains("unseen") is False
    assert (cache.hits, cache.misses, cache.evictions) == (0, 1, 0)

    cache.add("A")
    cache.add("B")
    assert cache.contains("A") is True
    assert (cache.hits, cache.misses, cache.evictions) == (1, 1, 0)

    cache.add("C")
    assert (cache.hits, cache.misses, cache.evictions) == (1, 1, 1)

    assert cache.contains("B") is False
    assert (cache.hits, cache.misses, cache.evictions) == (1, 2, 1)

    assert cache.contains("C") is True
    assert (cache.hits, cache.misses, cache.evictions) == (2, 2, 1)

    clock.advance(20.0)
    assert cache.contains("A") is False
    assert (cache.hits, cache.misses, cache.evictions) == (2, 3, 1)


def test_cache_add_does_not_count_expired_front_entry_as_live_eviction_and_stays_bounded():
    clock = _FakeClock(initial=100.0)
    cache = SlidingWindowDeduplicationCache(max_size=2, ttl_seconds=10.0, clock=clock)

    cache.add("k1")
    clock.advance(5.0)
    cache.add("k2")

    clock.advance(2.0)
    cache.add("k3")
    assert len(cache) == 2
    assert cache.evictions == 1
    assert cache.contains("k1") is False

    clock.advance(8.0)
    cache.add("k4")
    assert len(cache) == 2
    assert cache.evictions == 1
    assert cache.contains("k2") is False
    assert cache.contains("k3") is True
    assert cache.contains("k4") is True

    for i in range(50):
        cache.add(f"steady-{i}")
    assert len(cache) == 2
    assert cache.evictions == 51
