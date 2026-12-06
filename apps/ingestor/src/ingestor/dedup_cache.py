import math
import time
from collections import OrderedDict
from collections.abc import Callable
from datetime import UTC, datetime
from uuid import UUID

from schemas import TelemetryEvent

EventDedupKey = tuple[str, datetime]


def make_dedup_key(event: TelemetryEvent) -> EventDedupKey:
    return (str(UUID(event.event_id)), event.timestamp.astimezone(UTC))


class SlidingWindowDeduplicationCache:
    def __init__(
        self,
        max_size: int = 10_000,
        ttl_seconds: float = 300.0,
        clock: Callable[[], float] = time.monotonic,
    ) -> None:
        if max_size < 0:
            raise ValueError(f"max_size inválido: {max_size}.")
        if not math.isfinite(ttl_seconds) or ttl_seconds <= 0:
            raise ValueError(f"ttl_seconds inválido: {ttl_seconds}.")

        self._max_size = max_size
        self._ttl_seconds = ttl_seconds
        self._clock = clock
        self._entries: OrderedDict[EventDedupKey, float] = OrderedDict()
        self._hits = 0
        self._misses = 0
        self._evictions = 0

    @property
    def max_size(self) -> int:
        return self._max_size

    @property
    def ttl_seconds(self) -> float:
        return self._ttl_seconds

    @property
    def hits(self) -> int:
        return self._hits

    @property
    def misses(self) -> int:
        return self._misses

    @property
    def evictions(self) -> int:
        return self._evictions

    def contains(self, key: EventDedupKey) -> bool:
        if self._max_size == 0:
            self._misses += 1
            return False

        expires_at = self._entries.get(key)
        if expires_at is None:
            self._misses += 1
            return False

        if self._clock() >= expires_at:
            del self._entries[key]
            self._misses += 1
            return False

        self._entries.move_to_end(key)
        self._hits += 1
        return True

    def add(self, key: EventDedupKey) -> None:
        if self._max_size == 0:
            return

        now = self._clock()
        if key in self._entries:
            self._entries[key] = now + self._ttl_seconds
            self._entries.move_to_end(key)
            return

        while len(self._entries) >= self._max_size:
            _, oldest_expires = self._entries.popitem(last=False)
            if now < oldest_expires:
                self._evictions += 1

        self._entries[key] = now + self._ttl_seconds

    def purge_expired(self) -> int:
        return self._purge_expired_at(self._clock())

    def _purge_expired_at(self, now: float) -> int:
        expired_keys = [
            key for key, expires_at in self._entries.items() if now >= expires_at
        ]
        for key in expired_keys:
            del self._entries[key]
        return len(expired_keys)

    def __len__(self) -> int:
        return len(self._entries)
