import json
import logging
from typing import Any

log = logging.getLogger(__name__)


class Cache:
    """Thin JSON cache over Redis. Silently becomes a no-op if Redis is unavailable."""

    def __init__(self, redis_url: str, ttl_seconds: int):
        self.ttl = ttl_seconds
        self._redis = None
        if redis_url:
            try:
                import redis.asyncio as redis

                self._redis = redis.from_url(redis_url, decode_responses=True)
            except Exception as exc:  # pragma: no cover
                log.warning("Redis disabled: %s", exc)

    async def get(self, key: str) -> Any | None:
        if not self._redis:
            return None
        try:
            raw = await self._redis.get(key)
            return json.loads(raw) if raw else None
        except Exception as exc:
            log.warning("Cache get failed: %s", exc)
            return None

    async def set(self, key: str, value: Any) -> None:
        if not self._redis:
            return
        try:
            await self._redis.set(key, json.dumps(value), ex=self.ttl)
        except Exception as exc:
            log.warning("Cache set failed: %s", exc)

    async def ping(self) -> bool:
        if not self._redis:
            return False
        try:
            return bool(await self._redis.ping())
        except Exception:
            return False

    async def close(self) -> None:
        if self._redis:
            await self._redis.aclose()
