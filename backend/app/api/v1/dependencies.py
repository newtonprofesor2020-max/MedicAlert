import uuid
from dataclasses import dataclass
from fastapi import Depends, Header, Request
from sqlalchemy.ext.asyncio import AsyncSession
from app.core.security import Principal, require_tenant, resolve_principal
from app.infrastructure.database import get_session


@dataclass(slots=True)
class RequestContext:
    session: AsyncSession
    principal: Principal
    tenant_id: uuid.UUID


async def get_context(
    request: Request,
    session: AsyncSession = Depends(get_session),
    principal: Principal = Depends(resolve_principal),
    x_tenant_id: str | None = Header(default=None, alias="X-Tenant-ID"),
) -> RequestContext:
    tenant_id = await require_tenant(request, session, principal, x_tenant_id)
    return RequestContext(session=session, principal=principal, tenant_id=tenant_id)


async def get_public_context(
    session: AsyncSession = Depends(get_session),
    principal: Principal = Depends(resolve_principal),
) -> tuple[AsyncSession, Principal]:
    return session, principal
