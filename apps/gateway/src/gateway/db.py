from __future__ import annotations

import logging
from typing import Any

import asyncpg

logger = logging.getLogger("gateway.db")

DEFAULT_POOL_MIN_SIZE = 2
DEFAULT_POOL_MAX_SIZE = 10


async def create_pool(
    dsn: str,
    *,
    min_size: int = DEFAULT_POOL_MIN_SIZE,
    max_size: int = DEFAULT_POOL_MAX_SIZE,
) -> asyncpg.Pool:
    return await asyncpg.create_pool(dsn, min_size=min_size, max_size=max_size)


async def close_pool(pool: asyncpg.Pool | None) -> None:
    if pool is not None:
        await pool.close()


async def check_health(pool: Any | None, *, timeout: float = 2.0) -> bool:
    if pool is None:
        return False
    try:
        result = await pool.fetchval("SELECT 1", timeout=timeout)
        return result == 1
    except Exception:
        logger.warning("Falha na verificação de saúde do banco de dados.", exc_info=True)
        return False
