from contextlib import asynccontextmanager
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from redis.exceptions import RedisError
from sqlalchemy import text

from app.api.v1.routes import router as api_router
from app.core.config import get_settings
from app.core.errors import register_error_handlers
from app.infrastructure.cache import rate_limit, redis_client
from app.infrastructure.database import engine

settings = get_settings()


@asynccontextmanager
async def lifespan(_: FastAPI):
    yield
    await redis_client.aclose()
    await engine.dispose()


app = FastAPI(
    title=settings.app_name,
    version=settings.app_version,
    description="API SaaS de coordinación de medicación MedGuardian.",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list or ["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
app.middleware("http")(rate_limit)
register_error_handlers(app)


@app.get("/health/live", tags=["health"])
async def health_live() -> dict[str, str]:
    return {"status": "live"}


@app.get("/health/ready", tags=["health"])
async def health_ready() -> dict[str, str]:
    async with engine.connect() as conn:
        await conn.execute(text("select 1"))
    try:
        await redis_client.ping()
    except RedisError as exc:
        raise RuntimeError("Redis no disponible") from exc
    return {"status": "ready"}


app.include_router(api_router, prefix=settings.api_v1_prefix)
