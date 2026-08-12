import hashlib
import uuid
from dataclasses import dataclass
from fastapi import Header, HTTPException, Request
from jose import JWTError, jwt
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import get_settings
from app.infrastructure.tables import profiles, tenant_memberships

DEMO_OWNER_ID = uuid.UUID("00000000-0000-0000-0000-000000000001")
DEMO_TENANT_ID = uuid.UUID("11111111-1111-1111-1111-111111111111")


@dataclass(slots=True)
class Principal:
    user_id: uuid.UUID
    email: str | None = None
    raw_token: str | None = None


async def resolve_principal(
    authorization: str | None = Header(default=None, alias="Authorization"),
) -> Principal:
    settings = get_settings()
    if not authorization or not authorization.lower().startswith("bearer "):
        if settings.is_development:
            return Principal(user_id=DEMO_OWNER_ID, email="owner@medguardian.local")
        raise HTTPException(status_code=401, detail="Falta token Bearer.")

    token = authorization.split(" ", 1)[1].strip()
    if settings.is_development and token in {"dev-owner", "demo", "dev-token"}:
        return Principal(user_id=DEMO_OWNER_ID, email="owner@medguardian.local", raw_token=token)

    if settings.is_development and token.startswith("dev-user:"):
        try:
            user_id = uuid.UUID(token.split(":", 1)[1])
        except ValueError as exc:
            raise HTTPException(status_code=401, detail="Token local inválido.") from exc
        return Principal(user_id=user_id, email=None, raw_token=token)

    try:
        payload = jwt.get_unverified_claims(token)
    except JWTError as exc:
        raise HTTPException(status_code=401, detail="Token inválido.") from exc

    subject = payload.get("sub")
    if not subject:
        raise HTTPException(status_code=401, detail="Token sin sujeto.")
    try:
        user_id = uuid.UUID(subject)
    except ValueError as exc:
        raise HTTPException(status_code=401, detail="Sujeto de token inválido.") from exc

    issuer = payload.get("iss")
    audience = payload.get("aud")
    if not settings.is_development:
        if settings.supabase_jwt_issuer and issuer != settings.supabase_jwt_issuer:
            raise HTTPException(status_code=401, detail="Emisor de token no permitido.")
        if settings.supabase_jwt_audience and audience != settings.supabase_jwt_audience:
            raise HTTPException(status_code=401, detail="Audiencia de token no permitida.")

    return Principal(user_id=user_id, email=payload.get("email"), raw_token=token)


async def require_tenant(
    request: Request,
    session: AsyncSession,
    principal: Principal,
    x_tenant_id: str | None = Header(default=None, alias="X-Tenant-ID"),
) -> uuid.UUID:
    if not x_tenant_id:
        if get_settings().is_development:
            tenant_id = DEMO_TENANT_ID
        else:
            raise HTTPException(status_code=400, detail="Falta X-Tenant-ID.")
    else:
        try:
            tenant_id = uuid.UUID(x_tenant_id)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail="X-Tenant-ID inválido.") from exc

    result = await session.execute(
        select(tenant_memberships.c.id).where(
            tenant_memberships.c.tenant_id == tenant_id,
            tenant_memberships.c.user_id == principal.user_id,
            tenant_memberships.c.status == "active",
        )
    )
    if result.scalar_one_or_none() is None:
        raise HTTPException(status_code=403, detail="Usuario sin membresía activa en el tenant.")
    request.state.tenant_id = tenant_id
    return tenant_id


def hash_client_value(value: str | None) -> str | None:
    if not value:
        return None
    return hashlib.sha256(value.encode("utf-8")).hexdigest()
