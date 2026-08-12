import time
from collections.abc import Awaitable, Callable
from fastapi import HTTPException, Request
from redis.asyncio import Redis
from app.core.config import get_settings

settings = get_settings()
redis_client = Redis.from_url(settings.redis_url, decode_responses=True)


def parse_rate_limit(value: str) -> tuple[int, int]:
    amount, period = value.split("/", 1)
    seconds = {"second": 1, "minute": 60, "hour": 3600, "day": 86400}.get(period.rstrip("s"), 60)
    return int(amount), seconds


async def rate_limit(request: Request, call_next: Callable[[Request], Awaitable[object]]) -> object:
    if request.url.path.startswith("/health"):
        return await call_next(request)
    limit, window = parse_rate_limit(settings.rate_limit_default)
    client = request.client.host if request.client else "unknown"
    bucket = int(time.time() // window)
    key = f"rate:{client}:{bucket}"
    try:
        count = await redis_client.incr(key)
        if count == 1:
            await redis_client.expire(key, window + 5)
        if count > limit:
            raise HTTPException(status_code=429, detail="Límite de solicitudes excedido.")
    except RedisError:
        # En desarrollo no debe caerse el login ni la app si Redis tarda en iniciar.
        # Dejamos pasar la petición y seguimos usando el límite cuando Redis esté disponible.
        pass
    return await call_next(request)
