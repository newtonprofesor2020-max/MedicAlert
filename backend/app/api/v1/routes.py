from __future__ import annotations

import csv
import hashlib
import io
import secrets
import uuid
from datetime import UTC, date, datetime, time, timedelta
from typing import Any
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from fastapi import APIRouter, Body, Depends, Header, HTTPException, Query, Request, Response
from fastapi.encoders import jsonable_encoder
from fastapi.responses import StreamingResponse
from sqlalchemy import and_, func, insert, or_, select, update, text
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.v1.dependencies import RequestContext, get_context, get_public_context
from app.api.v1.schemas import (
    AcknowledgeIn,
    AdminUserIn,
    AdminUserLoginPatch,
    CaregiverIn,
    CaregiverPatch,
    ConfirmDoseIn,
    DeviceIn,
    EscalationPolicyIn,
    InvitationIn,
    LoginIn,
    MedicationIn,
    MedicationPatch,
    MemberPatch,
    PatientIn,
    PatientPatch,
    ReportIn,
    ResolveIn,
    ScheduleIn,
    SchedulePatch,
    SettingsPatch,
    SkipDoseIn,
    TenantIn,
    TenantPatch,
    WebhookIn,
)
from app.core.config import get_settings
from app.core.security import DEMO_OWNER_ID, DEMO_TENANT_ID, hash_client_value
from app.infrastructure.tables import (
    app_settings,
    audit_logs,
    devices,
    dose_confirmations,
    dose_occurrences,
    escalation_policies,
    escalation_steps,
    incidents,
    invitations,
    medications,
    medication_schedules,
    notification_deliveries,
    notification_outbox,
    notifications,
    patient_caregivers,
    patients,
    profiles,
    reports,
    tenant_memberships,
    tenants,
    webhook_events,
)

router = APIRouter()


def now_utc() -> datetime:
    return datetime.now(UTC)


def row_to_dict(row: Any) -> dict[str, Any]:
    if row is None:
        raise HTTPException(status_code=404, detail="Recurso no encontrado.")
    return dict(row._mapping if hasattr(row, "_mapping") else row)


def normalize_timezone(value: str | None) -> str:
    """Normalize and validate IANA time zones before saving schedules.

    PostgreSQL accepts any text in medication_schedules.timezone, but Python's
    ZoneInfo later needs a real IANA key. This prevents values like
    "America/La paz" from breaking the medication form with a 500 error.
    """
    raw = (value or "America/Lima").strip()
    key = raw.lower().replace(" ", "_")
    aliases = {
        "lima": "America/Lima",
        "peru": "America/Lima",
        "perú": "America/Lima",
        "america/lima": "America/Lima",
        "america/la_paz": "America/La_Paz",
        "bolivia": "America/La_Paz",
    }
    candidate = aliases.get(key, raw)
    if candidate == raw and "/" in raw:
        region, city = raw.split("/", 1)
        candidate = f"{region.strip().title()}/{city.strip().replace(' ', '_').title()}"
    try:
        ZoneInfo(candidate)
    except ZoneInfoNotFoundError as exc:
        raise HTTPException(
            status_code=422,
            detail=(
                "Zona horaria inválida. Para Lima, Perú usa America/Lima. "
                "Ejemplos válidos: America/Lima, America/La_Paz, America/Bogota."
            ),
        ) from exc
    return candidate




def password_hash(password: str) -> str:
    return hashlib.sha256(f"medguardian-local:{password}".encode("utf-8")).hexdigest()


def normalize_username(username: str) -> str:
    return username.strip().lower()


async def ensure_demo_owner(session: AsyncSession, tenant_id: uuid.UUID = DEMO_TENANT_ID) -> None:
    await session.execute(
        pg_insert(tenants)
        .values(id=tenant_id, type="family", name="Familia Demo", slug="familia-demo", status="active", plan_code="free", timezone_default="America/Lima")
        .on_conflict_do_nothing(index_elements=["id"])
    )
    await session.execute(
        pg_insert(profiles)
        .values(id=DEMO_OWNER_ID, full_name="Administrador", phone=None, locale="es", status="active")
        .on_conflict_do_nothing(index_elements=["id"])
    )
    await session.execute(
        pg_insert(tenant_memberships)
        .values(id=uuid.uuid4(), tenant_id=tenant_id, user_id=DEMO_OWNER_ID, role="owner", status="active", joined_at=now_utc())
        .on_conflict_do_nothing(index_elements=["tenant_id", "user_id"])
    )


async def get_local_users(session: AsyncSession, tenant_id: uuid.UUID) -> dict[str, Any]:
    result = await session.execute(select(app_settings.c.settings).where(app_settings.c.tenant_id == tenant_id))
    settings = result.scalar_one_or_none() or {}
    local_users = settings.get("local_users", {}) if isinstance(settings, dict) else {}
    return dict(local_users)


async def save_local_users(session: AsyncSession, tenant_id: uuid.UUID, local_users: dict[str, Any]) -> None:
    result = await session.execute(select(app_settings.c.settings).where(app_settings.c.tenant_id == tenant_id))
    settings = result.scalar_one_or_none() or {}
    if not isinstance(settings, dict):
        settings = {}
    settings["local_users"] = local_users
    stmt = pg_insert(app_settings).values(tenant_id=tenant_id, settings=settings)
    stmt = stmt.on_conflict_do_update(index_elements=["tenant_id"], set_={"settings": settings, "updated_at": now_utc()})
    await session.execute(stmt)


RELATIVES_SETTINGS_KEY = "patient_relatives"


def normalize_whatsapp_number(value: Any) -> str:
    digits = "".join(ch for ch in str(value or "") if ch.isdigit())
    if digits.startswith("00"):
        digits = digits[2:]
    return digits


def bool_from_payload(value: Any, default: bool = True) -> bool:
    if value is None:
        return default
    if isinstance(value, bool):
        return value
    return str(value).strip().lower() in {"1", "true", "yes", "si", "sí", "on"}


async def load_tenant_settings(session: AsyncSession, tenant_id: uuid.UUID) -> dict[str, Any]:
    result = await session.execute(select(app_settings.c.settings).where(app_settings.c.tenant_id == tenant_id))
    settings = result.scalar_one_or_none() or {}
    return dict(settings) if isinstance(settings, dict) else {}


async def save_tenant_settings(session: AsyncSession, tenant_id: uuid.UUID, settings: dict[str, Any]) -> None:
    stmt = pg_insert(app_settings).values(tenant_id=tenant_id, settings=settings, updated_at=now_utc())
    stmt = stmt.on_conflict_do_update(
        index_elements=["tenant_id"],
        set_={"settings": settings, "updated_at": now_utc()},
    )
    await session.execute(stmt)


def relatives_for_patient_from_settings(settings: dict[str, Any], patient_id: uuid.UUID | str) -> list[dict[str, Any]]:
    relatives_by_patient = settings.get(RELATIVES_SETTINGS_KEY, {})
    if not isinstance(relatives_by_patient, dict):
        return []
    items = relatives_by_patient.get(str(patient_id), [])
    if not isinstance(items, list):
        return []
    relatives = [dict(item) for item in items if isinstance(item, dict)]
    relatives.sort(key=lambda item: int(item.get("priority") or 9999))
    return relatives


def active_alert_relatives(relatives: list[dict[str, Any]]) -> list[dict[str, Any]]:
    items = []
    for item in relatives:
        if item.get("active") is False:
            continue
        if item.get("receives_alerts") is False:
            continue
        whatsapp = normalize_whatsapp_number(item.get("whatsapp"))
        if not whatsapp:
            continue
        clone = dict(item)
        clone["whatsapp"] = whatsapp
        items.append(clone)
    return items


def relative_payload(data: dict[str, Any], *, existing: dict[str, Any] | None = None) -> dict[str, Any]:
    current = dict(existing or {})
    if existing is None:
        current["id"] = str(uuid.uuid4())
        current["active"] = True

    if "name" in data or existing is None:
        name = str(data.get("name") or "").strip()
        if not name:
            raise HTTPException(status_code=422, detail="El nombre del pariente es obligatorio.")
        current["name"] = name

    if "relationship" in data or existing is None:
        relationship = str(data.get("relationship") or "Pariente").strip()
        current["relationship"] = relationship or "Pariente"

    if "whatsapp" in data or existing is None:
        whatsapp = normalize_whatsapp_number(data.get("whatsapp"))
        if len(whatsapp) < 8:
            raise HTTPException(status_code=422, detail="WhatsApp inválido. Usa código de país, por ejemplo 51997051720.")
        current["whatsapp"] = whatsapp

    if "receives_alerts" in data or existing is None:
        current["receives_alerts"] = bool_from_payload(data.get("receives_alerts"), True)

    if "priority" in data or existing is None:
        try:
            priority = int(data.get("priority") or current.get("priority") or 1)
        except (TypeError, ValueError):
            priority = 1
        current["priority"] = max(1, priority)

    current["updated_at"] = now_utc().isoformat()
    if "created_at" not in current:
        current["created_at"] = current["updated_at"]
    return current


def local_user_by_user_id(local_users: dict[str, Any], user_id: uuid.UUID | str) -> tuple[str | None, dict[str, Any] | None]:
    wanted = str(user_id)
    for username, local_user in local_users.items():
        if isinstance(local_user, dict) and local_user.get("user_id") == wanted:
            return username, local_user
    return None, None


async def try_repair_legacy_local_user(
    session: AsyncSession,
    tenant_id: uuid.UUID,
    username: str,
    password: str,
) -> dict[str, Any] | None:
    """Create a local-login record for old users created before local auth existed.

    This runs only in development. It lets a legacy member such as profile
    name "jhony" log in as "jhony@mifamilia.com" with the password they type,
    as long as there is exactly one active member matching the email prefix and
    that member has no existing local login.
    """
    settings = get_settings()
    if not settings.is_development or "@" not in username or len(password) < 6:
        return None

    email_prefix = username.split("@", 1)[0].strip().lower().replace(".", " ").replace("_", " ").replace("-", " ")
    if not email_prefix:
        return None

    result = await session.execute(
        select(tenant_memberships, profiles.c.full_name, profiles.c.phone)
        .join(profiles, profiles.c.id == tenant_memberships.c.user_id)
        .where(
            tenant_memberships.c.tenant_id == tenant_id,
            tenant_memberships.c.status == "active",
            profiles.c.status == "active",
            func.lower(profiles.c.full_name) == email_prefix,
        )
    )
    matches = result.mappings().all()
    if len(matches) != 1:
        return None

    member = row_to_dict(matches[0])
    local_users = await get_local_users(session, tenant_id)
    existing_username, _existing_user = local_user_by_user_id(local_users, member["user_id"])
    if existing_username is not None:
        return None

    local_users[username] = {
        "user_id": str(member["user_id"]),
        "email": username,
        "full_name": member.get("full_name") or username,
        "role": member.get("role") or "family_member",
        "password_hash": password_hash(password),
    }
    await save_local_users(session, tenant_id, local_users)
    await session.commit()
    return local_users[username]

def rows_to_list(rows: list[Any]) -> list[dict[str, Any]]:
    return [row_to_dict(row) for row in rows]


def encode(data: Any) -> Any:
    return jsonable_encoder(data)


def patch_payload(model: Any) -> dict[str, Any]:
    data = model.model_dump(exclude_unset=True)
    return {k: v for k, v in data.items() if v is not None}


async def audit(
    session: AsyncSession,
    *,
    tenant_id: uuid.UUID | None,
    actor_user_id: uuid.UUID | None,
    action: str,
    entity_type: str,
    entity_id: uuid.UUID | None,
    after_data: dict[str, Any] | None = None,
    request: Request | None = None,
) -> None:
    await session.execute(
        insert(audit_logs).values(
            tenant_id=tenant_id,
            actor_user_id=actor_user_id,
            action=action,
            entity_type=entity_type,
            entity_id=entity_id,
            after_data=after_data,
            ip_hash=hash_client_value(request.client.host if request and request.client else None),
            user_agent=request.headers.get("user-agent") if request else None,
        )
    )


async def fetch_one_tenant(ctx: RequestContext, table: Any, entity_id: uuid.UUID) -> dict[str, Any]:
    result = await ctx.session.execute(
        select(table).where(table.c.id == entity_id, table.c.tenant_id == ctx.tenant_id)
    )
    return row_to_dict(result.mappings().first())


PRIVILEGED_ROLES = {"owner", "admin"}


async def current_membership(ctx: RequestContext) -> dict[str, Any]:
    result = await ctx.session.execute(
        select(tenant_memberships).where(
            tenant_memberships.c.tenant_id == ctx.tenant_id,
            tenant_memberships.c.user_id == ctx.principal.user_id,
            tenant_memberships.c.status == "active",
        )
    )
    return row_to_dict(result.mappings().first())


def is_privileged_role(role: str | None) -> bool:
    return role in PRIVILEGED_ROLES


async def require_admin_role(ctx: RequestContext) -> dict[str, Any]:
    membership = await current_membership(ctx)
    if not is_privileged_role(membership.get("role")):
        raise HTTPException(status_code=403, detail="Solo un administrador puede realizar esta acción.")
    return membership


async def patient_access_condition(ctx: RequestContext) -> Any:
    membership = await current_membership(ctx)
    if is_privileged_role(membership.get("role")):
        return patients.c.tenant_id == ctx.tenant_id

    caregiver_patient_ids = (
        select(patient_caregivers.c.patient_id)
        .where(
            patient_caregivers.c.tenant_id == ctx.tenant_id,
            patient_caregivers.c.membership_id == membership["id"],
            patient_caregivers.c.active.is_(True),
        )
    )
    return and_(
        patients.c.tenant_id == ctx.tenant_id,
        or_(patients.c.user_id == ctx.principal.user_id, patients.c.id.in_(caregiver_patient_ids)),
    )


async def fetch_patient_scoped(ctx: RequestContext, patient_id: uuid.UUID) -> dict[str, Any]:
    result = await ctx.session.execute(
        select(patients).where(
            patients.c.id == patient_id,
            await patient_access_condition(ctx),
        )
    )
    return row_to_dict(result.mappings().first())


async def fetch_medication_scoped(ctx: RequestContext, medication_id: uuid.UUID) -> dict[str, Any]:
    medication = await fetch_one_tenant(ctx, medications, medication_id)
    await fetch_patient_scoped(ctx, medication["patient_id"])
    return medication


async def insert_entity(
    ctx: RequestContext,
    table: Any,
    values: dict[str, Any],
    request: Request,
    entity_type: str,
) -> dict[str, Any]:
    values.setdefault("id", uuid.uuid4())
    if "tenant_id" in table.c and "tenant_id" not in values:
        values["tenant_id"] = ctx.tenant_id
    result = await ctx.session.execute(insert(table).values(**values).returning(table))
    row = row_to_dict(result.mappings().one())
    await audit(
        ctx.session,
        tenant_id=ctx.tenant_id,
        actor_user_id=ctx.principal.user_id,
        action=f"{entity_type}.create",
        entity_type=entity_type,
        entity_id=row.get("id"),
        after_data=encode(row),
        request=request,
    )
    await ctx.session.commit()
    return row


async def update_entity(
    ctx: RequestContext,
    table: Any,
    entity_id: uuid.UUID,
    values: dict[str, Any],
    request: Request,
    entity_type: str,
) -> dict[str, Any]:
    if not values:
        return await fetch_one_tenant(ctx, table, entity_id)
    values["updated_at"] = now_utc() if "updated_at" in table.c else values.get("updated_at")
    values = {k: v for k, v in values.items() if k in table.c}
    result = await ctx.session.execute(
        update(table)
        .where(table.c.id == entity_id, table.c.tenant_id == ctx.tenant_id)
        .values(**values)
        .returning(table)
    )
    row = row_to_dict(result.mappings().first())
    await audit(
        ctx.session,
        tenant_id=ctx.tenant_id,
        actor_user_id=ctx.principal.user_id,
        action=f"{entity_type}.update",
        entity_type=entity_type,
        entity_id=entity_id,
        after_data=encode(row),
        request=request,
    )
    await ctx.session.commit()
    return row


async def soft_delete_entity(
    ctx: RequestContext, table: Any, entity_id: uuid.UUID, request: Request, entity_type: str) -> None:
    values = {"updated_at": now_utc()} if "updated_at" in table.c else {}
    if "status" in table.c:
        values["status"] = "inactive"
    elif "active" in table.c:
        values["active"] = False
    else:
        raise HTTPException(status_code=400, detail="El recurso no soporta baja lógica.")
    result = await ctx.session.execute(
        update(table).where(table.c.id == entity_id, table.c.tenant_id == ctx.tenant_id).values(**values)
    )
    if result.rowcount == 0:
        raise HTTPException(status_code=404, detail="Recurso no encontrado.")
    await audit(
        ctx.session,
        tenant_id=ctx.tenant_id,
        actor_user_id=ctx.principal.user_id,
        action=f"{entity_type}.deactivate",
        entity_type=entity_type,
        entity_id=entity_id,
        request=request,
    )
    await ctx.session.commit()


def page(items: list[dict[str, Any]], page_number: int, page_size: int, total: int | None = None) -> dict[str, Any]:
    return {"items": encode(items), "page": page_number, "page_size": page_size, "total": total if total is not None else len(items)}


def schedule_weekdays(schedule: dict[str, Any]) -> set[int]:
    recurrence_rule = schedule.get("recurrence_rule") or {}
    if not isinstance(recurrence_rule, dict):
        return set()

    raw_weekdays = recurrence_rule.get("weekdays") or []
    weekdays: set[int] = set()
    if isinstance(raw_weekdays, list):
        for raw_day in raw_weekdays:
            try:
                day = int(raw_day)
            except (TypeError, ValueError):
                continue
            if 0 <= day <= 6:
                weekdays.add(day)
    return weekdays


OCCURRENCE_LOOKAHEAD_HOURS = 24


def occurrence_window_from_schedule(schedule: dict[str, Any], hours: int = OCCURRENCE_LOOKAHEAD_HOURS) -> list[datetime]:
    """Build only the next 24 hours of dose occurrences in the schedule timezone.

    Important: do not use date.today(), because the backend container usually
    runs in UTC. For America/Lima, after 19:00 local time UTC is already the
    next day, and that was causing same-day doses to be skipped.
    """
    timezone = normalize_timezone(schedule.get("timezone"))
    tz = ZoneInfo(timezone)
    now = now_utc()
    # Generamos principalmente las siguientes 24 horas, pero aceptamos una
    # pequeña ventana hacia atras para una dosis creada en el mismo minuto.
    # Sin esto, si el usuario guarda 21:07 cuando ya son 21:07:20, no se crea
    # la ocurrencia y la alarma nunca tiene qué disparar.
    grace_minutes = int(schedule.get("grace_minutes") or 0)
    window_start = now - timedelta(minutes=max(grace_minutes, 5))
    local_now = window_start.astimezone(tz)
    window_end = now + timedelta(hours=hours)
    local_window_end = window_end.astimezone(tz)

    start_date = max(schedule["valid_from"], local_now.date())
    end_date = local_window_end.date()
    if schedule.get("valid_until") is not None:
        end_date = min(end_date, schedule["valid_until"])

    occurrences: list[datetime] = []
    current = start_date
    weekdays = schedule_weekdays(schedule)
    recurrence_type = schedule.get("recurrence_type") or "daily"

    while current <= end_date:
        if recurrence_type == "daily":
            should_add = True
        elif weekdays:
            should_add = current.weekday() in weekdays
        else:
            should_add = True

        if should_add:
            scheduled_at = datetime.combine(current, schedule["local_time"], tzinfo=tz).astimezone(UTC)
            if window_start <= scheduled_at <= window_end:
                occurrences.append(scheduled_at)

        current += timedelta(days=1)

    return occurrences


async def cancel_future_scheduled_occurrences(ctx: RequestContext, schedule_id: uuid.UUID) -> None:
    await ctx.session.execute(
        update(dose_occurrences)
        .where(
            dose_occurrences.c.schedule_id == schedule_id,
            dose_occurrences.c.tenant_id == ctx.tenant_id,
            dose_occurrences.c.scheduled_at_utc >= now_utc(),
            text("dose_occurrences.status = 'scheduled'::dose_status"),
        )
        .values(status=text("'cancelled'::dose_status"), updated_at=now_utc())
    )


async def generate_occurrences_for_schedule(ctx: RequestContext, schedule: dict[str, Any], hours: int = OCCURRENCE_LOOKAHEAD_HOURS) -> None:
    med_result = await ctx.session.execute(
        select(medications).where(
            medications.c.id == schedule["medication_id"],
            medications.c.tenant_id == ctx.tenant_id,
            medications.c.active.is_(True),
        )
    )
    med = row_to_dict(med_result.mappings().first())
    if schedule.get("active") is False:
        return

    timezone = normalize_timezone(schedule.get("timezone"))
    tz = ZoneInfo(timezone)
    for scheduled_at in occurrence_window_from_schedule(schedule, hours=hours):
        stmt = pg_insert(dose_occurrences).values(
            id=uuid.uuid4(),
            tenant_id=ctx.tenant_id,
            schedule_id=schedule["id"],
            patient_id=med["patient_id"],
            medication_id=med["id"],
            scheduled_at_utc=scheduled_at,
            scheduled_local_date=scheduled_at.astimezone(tz).date(),
            status="scheduled",
            source="scheduler",
        )
        stmt = stmt.on_conflict_do_nothing(index_elements=["schedule_id", "scheduled_at_utc"])
        await ctx.session.execute(stmt)


@router.get("/health/live", include_in_schema=False)
async def live() -> dict[str, str]:
    return {"status": "live"}


@router.post("/auth/login")
async def auth_login(data: LoginIn, ctx_tuple: tuple[AsyncSession, Any] = Depends(get_public_context)) -> dict[str, Any]:
    settings = get_settings()
    if not settings.is_development:
        raise HTTPException(status_code=503, detail="Para producción conecta Supabase Auth. Este login local es solo para desarrollo.")

    session, _principal = ctx_tuple
    tenant_id = data.tenant_id or DEMO_TENANT_ID
    username = normalize_username(data.username)
    await ensure_demo_owner(session, tenant_id)

    if username in {"admin", "owner", "owner@medguardian.local"} and data.password == "admin123":
        await session.commit()
        membership_result = await session.execute(
            select(tenant_memberships).where(
                tenant_memberships.c.tenant_id == tenant_id,
                tenant_memberships.c.user_id == DEMO_OWNER_ID,
                tenant_memberships.c.status == "active",
            )
        )
        profile_result = await session.execute(select(profiles).where(profiles.c.id == DEMO_OWNER_ID))
        return {
            "access_token": "dev-owner",
            "token_type": "bearer",
            "tenant_id": str(tenant_id),
            "profile": encode(row_to_dict(profile_result.mappings().one())),
            "membership": encode(row_to_dict(membership_result.mappings().one())),
        }

    login_password = data.password.strip()
    local_users = await get_local_users(session, tenant_id)
    local_user = local_users.get(username)
    if not local_user:
        local_user = await try_repair_legacy_local_user(session, tenant_id, username, login_password)
    if not local_user or local_user.get("password_hash") != password_hash(login_password):
        raise HTTPException(status_code=401, detail="Usuario o contraseña incorrectos.")

    user_id = uuid.UUID(local_user["user_id"])
    membership_result = await session.execute(
        select(tenant_memberships).where(
            tenant_memberships.c.tenant_id == tenant_id,
            tenant_memberships.c.user_id == user_id,
            tenant_memberships.c.status == "active",
        )
    )
    membership = membership_result.mappings().first()
    if membership is None:
        raise HTTPException(status_code=403, detail="Usuario inactivo o sin acceso al tenant.")

    profile_result = await session.execute(select(profiles).where(profiles.c.id == user_id, profiles.c.status == "active"))
    profile = profile_result.mappings().first()
    if profile is None:
        raise HTTPException(status_code=403, detail="Perfil inactivo.")

    return {
        "access_token": f"dev-user:{user_id}",
        "token_type": "bearer",
        "tenant_id": str(tenant_id),
        "profile": encode(row_to_dict(profile)),
        "membership": encode(row_to_dict(membership)),
    }


@router.get("/auth/me")
async def auth_me(ctx_tuple: tuple[AsyncSession, Any] = Depends(get_public_context)) -> dict[str, Any]:
    session, principal = ctx_tuple
    profile_result = await session.execute(select(profiles).where(profiles.c.id == principal.user_id))
    profile = profile_result.mappings().first()
    if profile is None and get_settings().is_development:
        await ensure_demo_owner(session)
        await session.commit()
        profile_result = await session.execute(select(profiles).where(profiles.c.id == principal.user_id))
        profile = profile_result.mappings().first()
    memberships_result = await session.execute(
        select(tenant_memberships, tenants.c.name.label("tenant_name"), tenants.c.slug.label("tenant_slug"))
        .join(tenants, tenants.c.id == tenant_memberships.c.tenant_id)
        .where(tenant_memberships.c.user_id == principal.user_id, tenant_memberships.c.status == "active")
    )
    return {"profile": encode(row_to_dict(profile)), "memberships": encode(rows_to_list(memberships_result.mappings().all()))}


@router.post("/auth/logout-all")
async def logout_all(ctx_tuple: tuple[AsyncSession, Any] = Depends(get_public_context)) -> dict[str, str]:
    return {"status": "accepted", "message": "Sesiones locales revocadas por el proveedor de identidad cuando está configurado."}


@router.get("/auth/sessions")
async def sessions(ctx_tuple: tuple[AsyncSession, Any] = Depends(get_public_context)) -> dict[str, list[Any]]:
    session, principal = ctx_tuple
    result = await session.execute(select(devices).where(devices.c.user_id == principal.user_id))
    return {"items": encode(rows_to_list(result.mappings().all()))}


@router.delete("/auth/sessions/{device_id}", status_code=204)
async def delete_session(device_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> Response:
    await ctx.session.execute(update(devices).where(devices.c.id == device_id, devices.c.user_id == ctx.principal.user_id).values(push_token=None))
    await ctx.session.commit()
    return Response(status_code=204)


@router.get("/tenants")
async def list_tenants(ctx_tuple: tuple[AsyncSession, Any] = Depends(get_public_context)) -> dict[str, Any]:
    session, principal = ctx_tuple
    result = await session.execute(
        select(tenants).join(tenant_memberships).where(tenant_memberships.c.user_id == principal.user_id)
    )
    return page(rows_to_list(result.mappings().all()), 1, 50)


@router.post("/tenants", status_code=201)
async def create_tenant(data: TenantIn, request: Request, ctx_tuple: tuple[AsyncSession, Any] = Depends(get_public_context)) -> dict[str, Any]:
    session, principal = ctx_tuple
    tenant_id = uuid.uuid4()
    await session.execute(insert(tenants).values(id=tenant_id, **data.model_dump()))
    await session.execute(
        pg_insert(profiles)
        .values(id=principal.user_id, full_name=principal.email or "Owner", locale="es")
        .on_conflict_do_nothing(index_elements=["id"])
    )
    await session.execute(
        insert(tenant_memberships).values(
            id=uuid.uuid4(), tenant_id=tenant_id, user_id=principal.user_id, role="owner", status="active", joined_at=now_utc()
        )
    )
    await audit(session, tenant_id=tenant_id, actor_user_id=principal.user_id, action="tenant.create", entity_type="tenant", entity_id=tenant_id, request=request)
    await session.commit()
    result = await session.execute(select(tenants).where(tenants.c.id == tenant_id))
    return encode(row_to_dict(result.mappings().one()))


@router.get("/tenants/{tenant_id}")
async def get_tenant(tenant_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    if tenant_id != ctx.tenant_id:
        raise HTTPException(status_code=403, detail="Tenant fuera del alcance actual.")
    result = await ctx.session.execute(select(tenants).where(tenants.c.id == tenant_id))
    return encode(row_to_dict(result.mappings().first()))


@router.patch("/tenants/{tenant_id}")
async def patch_tenant(tenant_id: uuid.UUID, data: TenantPatch, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    if tenant_id != ctx.tenant_id:
        raise HTTPException(status_code=403, detail="Tenant fuera del alcance actual.")
    values = patch_payload(data)
    values["updated_at"] = now_utc()
    result = await ctx.session.execute(update(tenants).where(tenants.c.id == tenant_id).values(**values).returning(tenants))
    row = row_to_dict(result.mappings().first())
    await audit(ctx.session, tenant_id=tenant_id, actor_user_id=ctx.principal.user_id, action="tenant.update", entity_type="tenant", entity_id=tenant_id, after_data=encode(row), request=request)
    await ctx.session.commit()
    return encode(row)


@router.get("/tenants/{tenant_id}/members")
async def members(tenant_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    if tenant_id != ctx.tenant_id:
        raise HTTPException(status_code=403, detail="Tenant fuera del alcance actual.")
    await require_admin_role(ctx)
    local_users = await get_local_users(ctx.session, tenant_id)
    result = await ctx.session.execute(
        select(tenant_memberships, profiles.c.full_name, profiles.c.phone)
        .join(profiles, profiles.c.id == tenant_memberships.c.user_id)
        .where(tenant_memberships.c.tenant_id == tenant_id)
        .order_by(profiles.c.full_name.asc())
    )
    items = rows_to_list(result.mappings().all())
    for item in items:
        login_username, local_user = local_user_by_user_id(local_users, item.get("user_id"))
        item["login_username"] = login_username
        item["login_enabled"] = local_user is not None
    return page(items, 1, 100)


@router.post("/tenants/{tenant_id}/invitations", status_code=201)
async def create_invitation(tenant_id: uuid.UUID, data: InvitationIn, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    if tenant_id != ctx.tenant_id:
        raise HTTPException(status_code=403, detail="Tenant fuera del alcance actual.")
    await require_admin_role(ctx)
    token = secrets.token_urlsafe(32)
    row = await insert_entity(ctx, invitations, {**data.model_dump(), "token": token, "created_by": ctx.principal.user_id}, request, "invitation")
    return encode(row)


@router.post("/invitations/{token}/accept")
async def accept_invitation(token: str, request: Request, ctx_tuple: tuple[AsyncSession, Any] = Depends(get_public_context)) -> dict[str, Any]:
    session, principal = ctx_tuple
    result = await session.execute(select(invitations).where(invitations.c.token == token, invitations.c.status == "pending"))
    invite = row_to_dict(result.mappings().first())
    await session.execute(
        pg_insert(profiles).values(id=principal.user_id, full_name=principal.email or "Nuevo usuario", locale="es").on_conflict_do_nothing(index_elements=["id"])
    )
    await session.execute(
        pg_insert(tenant_memberships)
        .values(id=uuid.uuid4(), tenant_id=invite["tenant_id"], user_id=principal.user_id, role=invite["role"], status="active", joined_at=now_utc())
        .on_conflict_do_nothing(index_elements=["tenant_id", "user_id"])
    )
    await session.execute(update(invitations).where(invitations.c.id == invite["id"]).values(status="accepted", accepted_by=principal.user_id, accepted_at=now_utc()))
    await audit(session, tenant_id=invite["tenant_id"], actor_user_id=principal.user_id, action="invitation.accept", entity_type="invitation", entity_id=invite["id"], request=request)
    await session.commit()
    return {"status": "accepted", "tenant_id": str(invite["tenant_id"])}


@router.patch("/tenants/{tenant_id}/members/{membership_id}")
async def patch_member(tenant_id: uuid.UUID, membership_id: uuid.UUID, data: MemberPatch, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    if tenant_id != ctx.tenant_id:
        raise HTTPException(status_code=403, detail="Tenant fuera del alcance actual.")
    await require_admin_role(ctx)
    values = patch_payload(data)
    values["updated_at"] = now_utc()
    result = await ctx.session.execute(update(tenant_memberships).where(tenant_memberships.c.id == membership_id, tenant_memberships.c.tenant_id == tenant_id).values(**values).returning(tenant_memberships))
    row = row_to_dict(result.mappings().first())
    await audit(ctx.session, tenant_id=tenant_id, actor_user_id=ctx.principal.user_id, action="member.update", entity_type="membership", entity_id=membership_id, after_data=encode(row), request=request)
    await ctx.session.commit()
    return encode(row)


@router.delete("/tenants/{tenant_id}/members/{membership_id}", status_code=204)
async def delete_member(tenant_id: uuid.UUID, membership_id: uuid.UUID, request: Request, ctx: RequestContext = Depends(get_context)) -> Response:
    if tenant_id != ctx.tenant_id:
        raise HTTPException(status_code=403, detail="Tenant fuera del alcance actual.")
    await require_admin_role(ctx)
    await ctx.session.execute(update(tenant_memberships).where(tenant_memberships.c.id == membership_id, tenant_memberships.c.tenant_id == tenant_id).values(status="inactive", updated_at=now_utc()))
    await audit(ctx.session, tenant_id=tenant_id, actor_user_id=ctx.principal.user_id, action="member.deactivate", entity_type="membership", entity_id=membership_id, request=request)
    await ctx.session.commit()
    return Response(status_code=204)


@router.get("/patients")
async def list_patients(ctx: RequestContext = Depends(get_context), page_number: int = Query(1, alias="page", ge=1), page_size: int = Query(20, ge=1, le=100)) -> dict[str, Any]:
    offset = (page_number - 1) * page_size
    access_condition = await patient_access_condition(ctx)
    where_condition = and_(access_condition, patients.c.status != 'inactive')
    result = await ctx.session.execute(
        select(patients)
        .where(where_condition)
        .order_by(patients.c.created_at.desc())
        .limit(page_size)
        .offset(offset)
    )
    count = await ctx.session.scalar(select(func.count()).select_from(patients).where(where_condition))
    return page(rows_to_list(result.mappings().all()), page_number, page_size, int(count or 0))


@router.post("/patients", status_code=201)
async def create_patient(data: PatientIn, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    values = data.model_dump()
    values["timezone"] = normalize_timezone(values.get("timezone"))
    values["user_id"] = ctx.principal.user_id
    row = await insert_entity(ctx, patients, values, request, "patient")

    membership = await current_membership(ctx)
    await ctx.session.execute(
        pg_insert(patient_caregivers)
        .values(
            id=uuid.uuid4(),
            tenant_id=ctx.tenant_id,
            patient_id=row["id"],
            membership_id=membership["id"],
            priority=1,
            receives_alerts=True,
            can_edit_medications=True,
            can_confirm_on_behalf=True,
            active=True,
        )
        .on_conflict_do_update(
            index_elements=["patient_id", "membership_id"],
            set_={"active": True, "can_edit_medications": True, "can_confirm_on_behalf": True},
        )
    )
    await ctx.session.commit()
    return encode(row)


@router.get("/patients/{patient_id}")
async def get_patient(patient_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    return encode(await fetch_patient_scoped(ctx, patient_id))


@router.patch("/patients/{patient_id}")
async def patch_patient(patient_id: uuid.UUID, data: PatientPatch, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_patient_scoped(ctx, patient_id)
    values = patch_payload(data)
    if values.get("timezone") is not None:
        values["timezone"] = normalize_timezone(values["timezone"])
    return encode(await update_entity(ctx, patients, patient_id, values, request, "patient"))


@router.delete("/patients/{patient_id}", status_code=204)
async def delete_patient(patient_id: uuid.UUID, request: Request, ctx: RequestContext = Depends(get_context)) -> Response:
    await fetch_patient_scoped(ctx, patient_id)
    await soft_delete_entity(ctx, patients, patient_id, request, "patient")
    await ctx.session.execute(
        update(medications)
        .where(medications.c.patient_id == patient_id, medications.c.tenant_id == ctx.tenant_id)
        .values(active=False, updated_at=now_utc())
    )
    await ctx.session.execute(
        update(medication_schedules)
        .where(
            medication_schedules.c.tenant_id == ctx.tenant_id,
            medication_schedules.c.medication_id.in_(
                select(medications.c.id).where(medications.c.patient_id == patient_id, medications.c.tenant_id == ctx.tenant_id)
            ),
        )
        .values(active=False, updated_at=now_utc())
    )
    await ctx.session.execute(
        update(dose_occurrences)
        .where(
            dose_occurrences.c.patient_id == patient_id,
            dose_occurrences.c.tenant_id == ctx.tenant_id,
            dose_occurrences.c.scheduled_at_utc >= now_utc(),
            text("dose_occurrences.status = 'scheduled'::dose_status"),
        )
        .values(status=text("'cancelled'::dose_status"), updated_at=now_utc())
    )
    await ctx.session.commit()
    return Response(status_code=204)


@router.get("/patients/{patient_id}/relatives")
async def list_relatives(patient_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_patient_scoped(ctx, patient_id)
    settings = await load_tenant_settings(ctx.session, ctx.tenant_id)
    relatives = relatives_for_patient_from_settings(settings, patient_id)
    return page([item for item in relatives if item.get("active") is not False], 1, 100)


@router.post("/patients/{patient_id}/relatives", status_code=201)
async def create_relative(
    patient_id: uuid.UUID,
    data: dict[str, Any] = Body(...),
    ctx: RequestContext = Depends(get_context),
) -> dict[str, Any]:
    await fetch_patient_scoped(ctx, patient_id)
    settings = await load_tenant_settings(ctx.session, ctx.tenant_id)
    relatives_by_patient = settings.get(RELATIVES_SETTINGS_KEY, {})
    if not isinstance(relatives_by_patient, dict):
        relatives_by_patient = {}
    relatives = relatives_for_patient_from_settings(settings, patient_id)
    payload = relative_payload(data)
    if not data.get("priority"):
        payload["priority"] = len([item for item in relatives if item.get("active") is not False]) + 1
    relatives.append(payload)
    relatives_by_patient[str(patient_id)] = relatives
    settings[RELATIVES_SETTINGS_KEY] = relatives_by_patient
    await save_tenant_settings(ctx.session, ctx.tenant_id, settings)
    await ctx.session.commit()
    return encode(payload)


@router.patch("/patients/{patient_id}/relatives/{relative_id}")
async def patch_relative(
    patient_id: uuid.UUID,
    relative_id: str,
    data: dict[str, Any] = Body(...),
    ctx: RequestContext = Depends(get_context),
) -> dict[str, Any]:
    await fetch_patient_scoped(ctx, patient_id)
    settings = await load_tenant_settings(ctx.session, ctx.tenant_id)
    relatives_by_patient = settings.get(RELATIVES_SETTINGS_KEY, {})
    if not isinstance(relatives_by_patient, dict):
        relatives_by_patient = {}
    relatives = relatives_for_patient_from_settings(settings, patient_id)
    for index, item in enumerate(relatives):
        if str(item.get("id")) == str(relative_id):
            updated = relative_payload(data, existing=item)
            relatives[index] = updated
            relatives_by_patient[str(patient_id)] = relatives
            settings[RELATIVES_SETTINGS_KEY] = relatives_by_patient
            await save_tenant_settings(ctx.session, ctx.tenant_id, settings)
            await ctx.session.commit()
            return encode(updated)
    raise HTTPException(status_code=404, detail="Pariente no encontrado.")


@router.delete("/patients/{patient_id}/relatives/{relative_id}", status_code=204)
async def delete_relative(patient_id: uuid.UUID, relative_id: str, ctx: RequestContext = Depends(get_context)) -> Response:
    await fetch_patient_scoped(ctx, patient_id)
    settings = await load_tenant_settings(ctx.session, ctx.tenant_id)
    relatives_by_patient = settings.get(RELATIVES_SETTINGS_KEY, {})
    if not isinstance(relatives_by_patient, dict):
        relatives_by_patient = {}
    relatives = relatives_for_patient_from_settings(settings, patient_id)
    for index, item in enumerate(relatives):
        if str(item.get("id")) == str(relative_id):
            item = dict(item)
            item["active"] = False
            item["updated_at"] = now_utc().isoformat()
            relatives[index] = item
            relatives_by_patient[str(patient_id)] = relatives
            settings[RELATIVES_SETTINGS_KEY] = relatives_by_patient
            await save_tenant_settings(ctx.session, ctx.tenant_id, settings)
            await ctx.session.commit()
            return Response(status_code=204)
    raise HTTPException(status_code=404, detail="Pariente no encontrado.")


@router.get("/patients/{patient_id}/caregivers")
async def list_caregivers(patient_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_patient_scoped(ctx, patient_id)
    result = await ctx.session.execute(select(patient_caregivers).where(patient_caregivers.c.patient_id == patient_id, patient_caregivers.c.tenant_id == ctx.tenant_id))
    return page(rows_to_list(result.mappings().all()), 1, 100)


@router.post("/patients/{patient_id}/caregivers", status_code=201)
async def create_caregiver(patient_id: uuid.UUID, data: CaregiverIn, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_patient_scoped(ctx, patient_id)
    return encode(await insert_entity(ctx, patient_caregivers, {**data.model_dump(), "patient_id": patient_id}, request, "patient_caregiver"))


@router.patch("/patients/{patient_id}/caregivers/{relationship_id}")
async def patch_caregiver(patient_id: uuid.UUID, relationship_id: uuid.UUID, data: CaregiverPatch, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_patient_scoped(ctx, patient_id)
    values = patch_payload(data)
    result = await ctx.session.execute(update(patient_caregivers).where(patient_caregivers.c.id == relationship_id, patient_caregivers.c.patient_id == patient_id, patient_caregivers.c.tenant_id == ctx.tenant_id).values(**values).returning(patient_caregivers))
    row = row_to_dict(result.mappings().first())
    await audit(ctx.session, tenant_id=ctx.tenant_id, actor_user_id=ctx.principal.user_id, action="patient_caregiver.update", entity_type="patient_caregiver", entity_id=relationship_id, after_data=encode(row), request=request)
    await ctx.session.commit()
    return encode(row)


@router.delete("/patients/{patient_id}/caregivers/{relationship_id}", status_code=204)
async def delete_caregiver(patient_id: uuid.UUID, relationship_id: uuid.UUID, request: Request, ctx: RequestContext = Depends(get_context)) -> Response:
    await ctx.session.execute(update(patient_caregivers).where(patient_caregivers.c.id == relationship_id, patient_caregivers.c.patient_id == patient_id, patient_caregivers.c.tenant_id == ctx.tenant_id).values(active=False))
    await audit(ctx.session, tenant_id=ctx.tenant_id, actor_user_id=ctx.principal.user_id, action="patient_caregiver.deactivate", entity_type="patient_caregiver", entity_id=relationship_id, request=request)
    await ctx.session.commit()
    return Response(status_code=204)


@router.get("/patients/{patient_id}/medications")
async def list_medications(patient_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_patient_scoped(ctx, patient_id)
    result = await ctx.session.execute(select(medications).where(medications.c.patient_id == patient_id, medications.c.tenant_id == ctx.tenant_id, medications.c.active.is_(True)).order_by(medications.c.created_at.desc()))
    return page(rows_to_list(result.mappings().all()), 1, 100)


@router.post("/patients/{patient_id}/medications", status_code=201)
async def create_medication(patient_id: uuid.UUID, data: MedicationIn, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_patient_scoped(ctx, patient_id)
    return encode(await insert_entity(ctx, medications, {**data.model_dump(), "patient_id": patient_id}, request, "medication"))


@router.get("/medications/{medication_id}")
async def get_medication(medication_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    return encode(await fetch_medication_scoped(ctx, medication_id))


@router.patch("/medications/{medication_id}")
async def patch_medication(medication_id: uuid.UUID, data: MedicationPatch, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_medication_scoped(ctx, medication_id)
    return encode(await update_entity(ctx, medications, medication_id, patch_payload(data), request, "medication"))


@router.delete("/medications/{medication_id}", status_code=204)
async def delete_medication(medication_id: uuid.UUID, request: Request, ctx: RequestContext = Depends(get_context)) -> Response:
    await fetch_medication_scoped(ctx, medication_id)
    await soft_delete_entity(ctx, medications, medication_id, request, "medication")
    await ctx.session.execute(
        update(medication_schedules)
        .where(medication_schedules.c.medication_id == medication_id, medication_schedules.c.tenant_id == ctx.tenant_id)
        .values(active=False, updated_at=now_utc())
    )
    await ctx.session.execute(
        update(dose_occurrences)
        .where(
            dose_occurrences.c.medication_id == medication_id,
            dose_occurrences.c.tenant_id == ctx.tenant_id,
            dose_occurrences.c.scheduled_at_utc >= now_utc(),
            text("dose_occurrences.status = 'scheduled'::dose_status"),
        )
        .values(status=text("'cancelled'::dose_status"), updated_at=now_utc())
    )
    await ctx.session.commit()
    return Response(status_code=204)


@router.post("/medications/{medication_id}/photo-upload-url")
async def photo_upload_url(medication_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_medication_scoped(ctx, medication_id)
    if not get_settings().supabase_service_role_key:
        raise HTTPException(status_code=503, detail="Supabase Storage no está configurado; no se emite URL ficticia.")
    return {"upload_url": None, "expires_in_seconds": get_settings().signed_url_ttl_seconds}


@router.get("/medications/{medication_id}/schedules")
async def list_schedules(medication_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_medication_scoped(ctx, medication_id)
    result = await ctx.session.execute(
        select(medication_schedules)
        .where(
            medication_schedules.c.medication_id == medication_id,
            medication_schedules.c.tenant_id == ctx.tenant_id,
        )
        .order_by(medication_schedules.c.local_time.asc())
    )
    return page(rows_to_list(result.mappings().all()), 1, 100)


@router.post("/medications/{medication_id}/schedules", status_code=201)
async def create_schedule(medication_id: uuid.UUID, data: ScheduleIn, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_medication_scoped(ctx, medication_id)
    values = data.model_dump()
    values["timezone"] = normalize_timezone(values.get("timezone"))
    row = await insert_entity(ctx, medication_schedules, {**values, "medication_id": medication_id}, request, "schedule")
    await generate_occurrences_for_schedule(ctx, row)
    await ctx.session.commit()
    return encode(row)


@router.get("/schedules/{schedule_id}")
async def get_schedule(schedule_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    return encode(await fetch_one_tenant(ctx, medication_schedules, schedule_id))


@router.patch("/schedules/{schedule_id}")
async def patch_schedule(schedule_id: uuid.UUID, data: SchedulePatch, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    values = patch_payload(data)
    if values.get("timezone") is not None:
        values["timezone"] = normalize_timezone(values["timezone"])
    values["version"] = medication_schedules.c.version + 1
    row = await update_entity(ctx, medication_schedules, schedule_id, values, request, "schedule")
    await cancel_future_scheduled_occurrences(ctx, schedule_id)
    await generate_occurrences_for_schedule(ctx, row)
    await ctx.session.commit()
    return encode(row)


@router.delete("/schedules/{schedule_id}", status_code=204)
async def delete_schedule(schedule_id: uuid.UUID, request: Request, ctx: RequestContext = Depends(get_context)) -> Response:
    await soft_delete_entity(ctx, medication_schedules, schedule_id, request, "schedule")
    await ctx.session.execute(
        update(dose_occurrences)
        .where(
            dose_occurrences.c.schedule_id == schedule_id,
            dose_occurrences.c.tenant_id == ctx.tenant_id,
            dose_occurrences.c.scheduled_at_utc >= now_utc(),
            text("dose_occurrences.status = 'scheduled'::dose_status"),
        )
        .values(status=text("'cancelled'::dose_status"), updated_at=now_utc())
    )
    await ctx.session.commit()
    return Response(status_code=204)


@router.post("/schedules/{schedule_id}/preview")
async def preview_schedule(schedule_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    schedule = await fetch_one_tenant(ctx, medication_schedules, schedule_id)
    return {"items": [dt.isoformat() for dt in occurrence_window_from_schedule(schedule)]}


@router.get("/patients/{patient_id}/dose-occurrences")
async def list_occurrences(patient_id: uuid.UUID, ctx: RequestContext = Depends(get_context), from_at: datetime | None = Query(None), to_at: datetime | None = Query(None)) -> dict[str, Any]:
    await fetch_patient_scoped(ctx, patient_id)
    conditions = [dose_occurrences.c.patient_id == patient_id, dose_occurrences.c.tenant_id == ctx.tenant_id]
    if from_at:
        conditions.append(dose_occurrences.c.scheduled_at_utc >= from_at)
    if to_at:
        conditions.append(dose_occurrences.c.scheduled_at_utc <= to_at)

    result = await ctx.session.execute(
        select(
            dose_occurrences,
            patients.c.first_name.label("patient_first_name"),
            patients.c.last_name.label("patient_last_name"),
            medications.c.name.label("medication_name"),
            medications.c.strength.label("medication_strength"),
            medications.c.pharmaceutical_form.label("medication_form"),
            medications.c.instructions.label("medication_instructions"),
            medications.c.color.label("medication_color"),
            medications.c.shape.label("medication_shape"),
            medications.c.start_date.label("medication_start_date"),
            medications.c.end_date.label("medication_end_date"),
            medication_schedules.c.local_time.label("schedule_local_time"),
            medication_schedules.c.timezone.label("schedule_timezone"),
            medication_schedules.c.valid_from.label("schedule_valid_from"),
            medication_schedules.c.valid_until.label("schedule_valid_until"),
            medication_schedules.c.grace_minutes.label("schedule_grace_minutes"),
            medication_schedules.c.recurrence_type.label("schedule_recurrence_type"),
        )
        .select_from(
            dose_occurrences
            .join(medications, medications.c.id == dose_occurrences.c.medication_id)
            .join(medication_schedules, medication_schedules.c.id == dose_occurrences.c.schedule_id)
            .join(patients, patients.c.id == dose_occurrences.c.patient_id)
        )
        .where(and_(*conditions))
        .order_by(dose_occurrences.c.scheduled_at_utc.asc())
    )
    return page(rows_to_list(result.mappings().all()), 1, 200)


@router.get("/dose-occurrences/{occurrence_id}")
async def get_occurrence(occurrence_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    occurrence = await fetch_one_tenant(ctx, dose_occurrences, occurrence_id)
    await fetch_patient_scoped(ctx, occurrence["patient_id"])
    return encode(occurrence)


@router.post("/dose-occurrences/{occurrence_id}/confirm")
async def confirm_occurrence(occurrence_id: uuid.UUID, data: ConfirmDoseIn, request: Request, ctx: RequestContext = Depends(get_context), idempotency_key: str | None = Header(default=None, alias="Idempotency-Key")) -> dict[str, Any]:
    key = idempotency_key or f"auto:{occurrence_id}:{ctx.principal.user_id}:{data.confirmed_at_client.isoformat()}"
    existing = await ctx.session.execute(select(dose_confirmations).where(dose_confirmations.c.tenant_id == ctx.tenant_id, dose_confirmations.c.idempotency_key == key))
    existing_row = existing.mappings().first()
    if existing_row:
        occurrence = await fetch_one_tenant(ctx, dose_occurrences, occurrence_id)
        return {"status": "idempotent", "occurrence": encode(occurrence), "confirmation": encode(row_to_dict(existing_row))}
    occurrence = await fetch_one_tenant(ctx, dose_occurrences, occurrence_id)
    await fetch_patient_scoped(ctx, occurrence["patient_id"])
    delay = int((data.confirmed_at_client - occurrence["scheduled_at_utc"]).total_seconds())
    loc = data.location or {}
    confirmation_id = uuid.uuid4()
    await ctx.session.execute(
        insert(dose_confirmations).values(
            id=confirmation_id,
            tenant_id=ctx.tenant_id,
            occurrence_id=occurrence_id,
            patient_id=occurrence["patient_id"],
            confirmed_by_user_id=ctx.principal.user_id,
            device_id=data.device_id,
            confirmation_method=data.method,
            confirmed_at_client=data.confirmed_at_client,
            latitude=loc.get("latitude"),
            longitude=loc.get("longitude"),
            battery_percent=data.battery_percent,
            note=data.note,
            idempotency_key=key,
        )
    )
    await ctx.session.execute(
    update(dose_occurrences)
        .where(
            dose_occurrences.c.id == occurrence_id,
            dose_occurrences.c.tenant_id == ctx.tenant_id
        )
        .values(
            status=text("'confirmed'::dose_status"),
            confirmed_at=data.confirmed_at_client,
            delay_seconds=delay,
            updated_at=now_utc()
        )
    )
    await ctx.session.execute(
        update(incidents)
        .where(
            incidents.c.occurrence_id == occurrence_id,
            incidents.c.tenant_id == ctx.tenant_id,
            text("incidents.status IN ('open'::incident_status, 'acknowledged'::incident_status)"),
        )
        .values(
            status=text("'resolved'::incident_status"),
            closed_at=now_utc(),
            close_reason="closed_on_confirmation",
            updated_at=now_utc(),
        )
    )
    await audit(ctx.session, tenant_id=ctx.tenant_id, actor_user_id=ctx.principal.user_id, action="dose.confirm", entity_type="dose_occurrence", entity_id=occurrence_id, request=request)
    await ctx.session.commit()
    updated = await fetch_one_tenant(ctx, dose_occurrences, occurrence_id)
    return {"status": "confirmed", "occurrence": encode(updated), "confirmation_id": str(confirmation_id)}


@router.post("/dose-occurrences/{occurrence_id}/skip")
async def skip_occurrence(occurrence_id: uuid.UUID, data: SkipDoseIn, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    row = await update_entity(ctx, dose_occurrences, occurrence_id, {"status": "skipped"}, request, "dose_occurrence")
    return {"status": "skipped", "reason": data.reason, "occurrence": encode(row)}


@router.post("/sync/pull")
async def sync_pull(ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    result = await ctx.session.execute(select(patients).where(patients.c.tenant_id == ctx.tenant_id))
    patient_items = rows_to_list(result.mappings().all())
    med_result = await ctx.session.execute(select(medications).where(medications.c.tenant_id == ctx.tenant_id, medications.c.active.is_(True)))
    occ_result = await ctx.session.execute(select(dose_occurrences).where(dose_occurrences.c.tenant_id == ctx.tenant_id, dose_occurrences.c.scheduled_at_utc >= now_utc() - timedelta(days=1)).order_by(dose_occurrences.c.scheduled_at_utc.asc()).limit(500))
    return {"server_time": now_utc().isoformat(), "patients": encode(patient_items), "medications": encode(rows_to_list(med_result.mappings().all())), "dose_occurrences": encode(rows_to_list(occ_result.mappings().all()))}


@router.post("/sync/push")
async def sync_push(payload: dict[str, Any], request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    confirmations = payload.get("confirmations", [])
    accepted: list[Any] = []
    rejected: list[Any] = []
    for item in confirmations:
        try:
            occurrence_id = uuid.UUID(item["occurrence_id"])
            data = ConfirmDoseIn.model_validate(item["payload"])
            fake_request = request
            result = await confirm_occurrence(occurrence_id, data, fake_request, ctx, item.get("idempotency_key"))
            accepted.append(result)
        except Exception as exc:  # noqa: BLE001 - each local operation must report its own result
            rejected.append({"item": item.get("local_id"), "error": str(exc)})
    return {"accepted": encode(accepted), "rejected": encode(rejected)}


@router.get("/patients/{patient_id}/escalation-policy")
async def get_escalation_policy(patient_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_one_tenant(ctx, patients, patient_id)
    result = await ctx.session.execute(select(escalation_policies).where(escalation_policies.c.patient_id == patient_id, escalation_policies.c.tenant_id == ctx.tenant_id, escalation_policies.c.active.is_(True)).limit(1))
    policy = result.mappings().first()
    if policy is None:
        raise HTTPException(status_code=404, detail="Política no configurada.")
    step_result = await ctx.session.execute(select(escalation_steps).where(escalation_steps.c.policy_id == policy["id"]).order_by(escalation_steps.c.step_order.asc()))
    return {"policy": encode(row_to_dict(policy)), "steps": encode(rows_to_list(step_result.mappings().all()))}


@router.put("/patients/{patient_id}/escalation-policy")
async def put_escalation_policy(patient_id: uuid.UUID, data: EscalationPolicyIn, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_one_tenant(ctx, patients, patient_id)
    await ctx.session.execute(update(escalation_policies).where(escalation_policies.c.patient_id == patient_id, escalation_policies.c.tenant_id == ctx.tenant_id).values(active=False, updated_at=now_utc()))
    policy_id = uuid.uuid4()
    await ctx.session.execute(insert(escalation_policies).values(id=policy_id, tenant_id=ctx.tenant_id, patient_id=patient_id, name=data.name, start_after_minutes=data.start_after_minutes, close_on_confirmation=data.close_on_confirmation, active=data.active))
    for step in data.steps:
        await ctx.session.execute(insert(escalation_steps).values(id=uuid.uuid4(), tenant_id=ctx.tenant_id, policy_id=policy_id, **step.model_dump()))
    await audit(ctx.session, tenant_id=ctx.tenant_id, actor_user_id=ctx.principal.user_id, action="escalation_policy.replace", entity_type="escalation_policy", entity_id=policy_id, request=request)
    await ctx.session.commit()
    return await get_escalation_policy(patient_id, ctx)


@router.get("/incidents")
async def list_incidents(ctx: RequestContext = Depends(get_context), status: str | None = None) -> dict[str, Any]:
    conditions = [incidents.c.tenant_id == ctx.tenant_id]

    if status:
        allowed_statuses = {"open", "acknowledged", "closed", "resolved"}

        if status not in allowed_statuses:
            raise HTTPException(status_code=400, detail="Estado de incidente inválido")

        conditions.append(text(f"incidents.status = '{status}'::incident_status"))

    result = await ctx.session.execute(
        select(incidents)
        .where(and_(*conditions))
        .order_by(incidents.c.opened_at.desc())
    )

    return page(rows_to_list(result.mappings().all()), 1, 100)


@router.get("/incidents/{incident_id}")
async def get_incident(incident_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    return encode(await fetch_one_tenant(ctx, incidents, incident_id))


@router.post("/incidents/{incident_id}/acknowledge")
async def acknowledge_incident(incident_id: uuid.UUID, data: AcknowledgeIn, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    row = await update_entity(ctx, incidents, incident_id, {"status": "acknowledged", "acknowledged_at": now_utc(), "acknowledged_by": ctx.principal.user_id}, request, "incident")
    return {"status": "acknowledged", "note": data.note, "incident": encode(row)}


@router.post("/incidents/{incident_id}/resolve")
async def resolve_incident(incident_id: uuid.UUID, data: ResolveIn, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    row = await update_entity(ctx, incidents, incident_id, {"status": "resolved", "closed_at": now_utc(), "close_reason": data.close_reason}, request, "incident")
    return {"status": "resolved", "incident": encode(row)}


@router.get("/incidents/{incident_id}/deliveries")
async def incident_deliveries(incident_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await fetch_one_tenant(ctx, incidents, incident_id)
    result = await ctx.session.execute(
        select(notification_deliveries)
        .join(notification_outbox, notification_outbox.c.id == notification_deliveries.c.outbox_id)
        .where(notification_outbox.c.aggregate_id == incident_id, notification_deliveries.c.tenant_id == ctx.tenant_id)
    )
    return page(rows_to_list(result.mappings().all()), 1, 100)


@router.get("/notifications")
async def list_notifications(ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    result = await ctx.session.execute(select(notifications).where(notifications.c.tenant_id == ctx.tenant_id, notifications.c.user_id == ctx.principal.user_id).order_by(notifications.c.created_at.desc()))
    return page(rows_to_list(result.mappings().all()), 1, 100)


@router.patch("/notifications/{notification_id}/read")
async def read_notification(notification_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    result = await ctx.session.execute(update(notifications).where(notifications.c.id == notification_id, notifications.c.tenant_id == ctx.tenant_id, notifications.c.user_id == ctx.principal.user_id).values(read_at=now_utc()).returning(notifications))
    await ctx.session.commit()
    return encode(row_to_dict(result.mappings().first()))


@router.post("/devices", status_code=201)
async def register_device(data: DeviceIn, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    result = await ctx.session.execute(insert(devices).values(id=uuid.uuid4(), tenant_id=ctx.tenant_id, user_id=ctx.principal.user_id, **data.model_dump()).returning(devices))
    await ctx.session.commit()
    return encode(row_to_dict(result.mappings().one()))


@router.delete("/devices/{device_id}", status_code=204)
async def delete_device(device_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> Response:
    await ctx.session.execute(update(devices).where(devices.c.id == device_id, devices.c.tenant_id == ctx.tenant_id, devices.c.user_id == ctx.principal.user_id).values(push_token=None))
    await ctx.session.commit()
    return Response(status_code=204)


@router.post("/notifications/test")
async def test_notification(ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    if not get_settings().firebase_project_id:
        raise HTTPException(status_code=503, detail="FCM no está configurado; prueba no ejecutada.")
    return {"status": "queued"}


@router.get("/dashboard/today")
async def dashboard_today(ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    today = date.today()
    visible_patient_ids = select(patients.c.id).where(await patient_access_condition(ctx), patients.c.status != 'inactive')
    result = await ctx.session.execute(
        select(dose_occurrences).where(
            dose_occurrences.c.tenant_id == ctx.tenant_id,
            dose_occurrences.c.scheduled_local_date == today,
            dose_occurrences.c.patient_id.in_(visible_patient_ids),
        )
    )
    items = rows_to_list(result.mappings().all())
    summary = {"scheduled": 0, "confirmed": 0, "missed": 0, "overdue": 0, "skipped": 0, "cancelled": 0}
    for item in items:
        summary[item["status"]] = summary.get(item["status"], 0) + 1
    return {"date": today.isoformat(), "summary": summary, "items": encode(items)}


@router.get("/dashboard/compliance")
async def dashboard_compliance(ctx: RequestContext = Depends(get_context), days: int = Query(30, ge=1, le=365)) -> dict[str, Any]:
    since = now_utc() - timedelta(days=days)
    visible_patient_ids = select(patients.c.id).where(await patient_access_condition(ctx), patients.c.status != 'inactive')
    result = await ctx.session.execute(
        select(dose_occurrences.c.status, func.count().label("total"))
        .where(
            dose_occurrences.c.tenant_id == ctx.tenant_id,
            dose_occurrences.c.scheduled_at_utc >= since,
            dose_occurrences.c.patient_id.in_(visible_patient_ids),
        )
        .group_by(dose_occurrences.c.status)
    )
    counts = {row["status"]: row["total"] for row in result.mappings().all()}
    total = sum(counts.values())
    confirmed = counts.get("confirmed", 0)
    return {"days": days, "total": total, "confirmed": confirmed, "compliance_rate": (confirmed / total if total else 0), "by_status": counts}


@router.post("/reports", status_code=202)
async def create_report(data: ReportIn, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    report_id = uuid.uuid4()
    await ctx.session.execute(insert(reports).values(id=report_id, tenant_id=ctx.tenant_id, requested_by=ctx.principal.user_id, report_type=data.report_type, parameters=data.parameters, status="completed"))
    await ctx.session.commit()
    return {"id": str(report_id), "status": "completed"}


@router.get("/reports/{report_id}")
async def get_report(report_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    return encode(await fetch_one_tenant(ctx, reports, report_id))


@router.get(
    "/reports/{report_id}/download",
    response_class=StreamingResponse,
    responses={
        200: {
            "description": "Reporte de cumplimiento en CSV",
            "content": {"text/csv": {"schema": {"type": "string", "format": "binary"}}},
        }
    },
)
async def download_report(report_id: uuid.UUID, ctx: RequestContext = Depends(get_context)) -> StreamingResponse:
    report = await fetch_one_tenant(ctx, reports, report_id)
    parameters = report.get("parameters") if isinstance(report.get("parameters"), dict) else {}
    days = parameters.get("days", 30)

    try:
        days = int(days)
    except (TypeError, ValueError):
        days = 30
    days = max(1, min(days, 365))

    since = now_utc() - timedelta(days=days)
    visible_patient_ids = select(patients.c.id).where(await patient_access_condition(ctx), patients.c.status != 'inactive')
    result = await ctx.session.execute(
        select(dose_occurrences)
        .where(
            dose_occurrences.c.tenant_id == ctx.tenant_id,
            dose_occurrences.c.scheduled_at_utc >= since,
            dose_occurrences.c.patient_id.in_(visible_patient_ids),
        )
        .order_by(dose_occurrences.c.scheduled_at_utc.desc())
        .limit(1000)
    )

    buffer = io.StringIO()
    buffer.write("\ufeff")
    writer = csv.writer(buffer)
    writer.writerow([
        "id",
        "patient_id",
        "medication_id",
        "scheduled_at_utc",
        "status",
        "confirmed_at",
        "delay_seconds",
    ])
    for item in rows_to_list(result.mappings().all()):
        writer.writerow([
            item["id"],
            item["patient_id"],
            item["medication_id"],
            item["scheduled_at_utc"],
            item["status"],
            item["confirmed_at"],
            item["delay_seconds"],
        ])
    buffer.seek(0)
    filename = f"medguardian-compliance-{days}d-{report_id}.csv"
    return StreamingResponse(
        iter([buffer.getvalue()]),
        media_type="text/csv; charset=utf-8",
        headers={"Content-Disposition": f"attachment; filename={filename}"},
    )


@router.get("/settings")
async def get_settings_endpoint(ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    result = await ctx.session.execute(select(app_settings).where(app_settings.c.tenant_id == ctx.tenant_id))
    row = result.mappings().first()
    return encode(row_to_dict(row)) if row else {"tenant_id": str(ctx.tenant_id), "settings": {"language": "es", "theme": "system"}}


@router.patch("/settings")
async def patch_settings(data: SettingsPatch, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    stmt = pg_insert(app_settings).values(tenant_id=ctx.tenant_id, settings=data.settings, updated_at=now_utc())
    stmt = stmt.on_conflict_do_update(index_elements=["tenant_id"], set_={"settings": data.settings, "updated_at": now_utc()}).returning(app_settings)
    result = await ctx.session.execute(stmt)
    await ctx.session.commit()
    return encode(row_to_dict(result.mappings().one()))


@router.get("/plans")
async def plans() -> dict[str, Any]:
    return {"items": [{"code": "free", "name": "Familiar Free", "max_patients": 1}, {"code": "family_plus", "name": "Family Plus", "max_patients": 5}, {"code": "org", "name": "Organización", "max_patients": None}]}


@router.get("/subscription")
async def subscription(ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    result = await ctx.session.execute(select(tenants.c.plan_code, tenants.c.status).where(tenants.c.id == ctx.tenant_id))
    row = row_to_dict(result.mappings().first())
    return {"tenant_id": str(ctx.tenant_id), "plan_code": row["plan_code"], "status": row["status"]}


@router.post("/subscription/checkout-session")
async def checkout_session() -> dict[str, Any]:
    raise HTTPException(status_code=503, detail="Pagos deshabilitados. Configure STRIPE_SECRET_KEY o MERCADOPAGO_ACCESS_TOKEN.")


@router.post("/webhooks/payments/{provider}")
async def payment_webhook(provider: str, data: WebhookIn, ctx_tuple: tuple[AsyncSession, Any] = Depends(get_public_context)) -> dict[str, str]:
    session, _principal = ctx_tuple
    stmt = pg_insert(webhook_events).values(id=uuid.uuid4(), provider=provider, provider_event_id=data.provider_event_id, payload=data.payload)
    stmt = stmt.on_conflict_do_nothing(index_elements=["provider", "provider_event_id"])
    await session.execute(stmt)
    await session.commit()
    return {"status": "accepted"}


@router.get("/admin/tenants")
async def admin_tenants(ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await require_admin_role(ctx)
    result = await ctx.session.execute(select(tenants).order_by(tenants.c.created_at.desc()).limit(200))
    return page(rows_to_list(result.mappings().all()), 1, 200)


@router.get("/admin/users")
async def admin_users(ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await require_admin_role(ctx)
    result = await ctx.session.execute(select(profiles).order_by(profiles.c.created_at.desc()).limit(200))
    return page(rows_to_list(result.mappings().all()), 1, 200)


@router.post("/admin/users", status_code=201)
async def admin_create_user(data: AdminUserIn, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await require_admin_role(ctx)
    username = normalize_username(data.email)
    local_users = await get_local_users(ctx.session, ctx.tenant_id)
    if username in local_users:
        raise HTTPException(status_code=409, detail="Ya existe un usuario local con ese correo.")

    user_id = uuid.uuid4()
    membership_id = uuid.uuid4()
    await ctx.session.execute(
        pg_insert(profiles)
        .values(id=user_id, full_name=data.full_name, phone=data.phone, locale="es", status="active")
        .on_conflict_do_nothing(index_elements=["id"])
    )
    await ctx.session.execute(
        pg_insert(tenant_memberships)
        .values(
            id=membership_id,
            tenant_id=ctx.tenant_id,
            user_id=user_id,
            role=data.role,
            status="active",
            invited_by=ctx.principal.user_id,
            joined_at=now_utc(),
        )
        .on_conflict_do_nothing(index_elements=["tenant_id", "user_id"])
    )
    local_users[username] = {
        "user_id": str(user_id),
        "email": username,
        "full_name": data.full_name,
        "role": data.role,
        "password_hash": password_hash(data.password),
    }
    await save_local_users(ctx.session, ctx.tenant_id, local_users)
    await audit(
        ctx.session,
        tenant_id=ctx.tenant_id,
        actor_user_id=ctx.principal.user_id,
        action="admin.user.create",
        entity_type="profile",
        entity_id=user_id,
        after_data={"email": username, "full_name": data.full_name, "role": data.role},
        request=request,
    )
    await ctx.session.commit()
    return {
        "profile": {"id": str(user_id), "full_name": data.full_name, "phone": data.phone, "status": "active"},
        "membership": {"id": str(membership_id), "tenant_id": str(ctx.tenant_id), "user_id": str(user_id), "role": data.role, "status": "active"},
        "login_username": username,
    }


@router.post("/admin/users/{user_id}/login")
async def admin_set_user_login(user_id: uuid.UUID, data: AdminUserLoginPatch, request: Request, ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await require_admin_role(ctx)
    username = normalize_username(str(data.email))
    membership_result = await ctx.session.execute(
        select(tenant_memberships, profiles.c.full_name, profiles.c.phone)
        .join(profiles, profiles.c.id == tenant_memberships.c.user_id)
        .where(
            tenant_memberships.c.tenant_id == ctx.tenant_id,
            tenant_memberships.c.user_id == user_id,
            profiles.c.status == "active",
        )
    )
    member = row_to_dict(membership_result.mappings().first())
    local_users = await get_local_users(ctx.session, ctx.tenant_id)

    # Un usuario solo debe tener una cuenta local activa. Si antes se creó con
    # otro correo o con una contraseña incorrecta, aquí se repara.
    for key, value in list(local_users.items()):
        if isinstance(value, dict) and value.get("user_id") == str(user_id) and key != username:
            del local_users[key]

    local_users[username] = {
        "user_id": str(user_id),
        "email": username,
        "full_name": member.get("full_name") or username,
        "role": member.get("role") or "family_member",
        "password_hash": password_hash(data.password.strip()),
    }
    await save_local_users(ctx.session, ctx.tenant_id, local_users)
    await audit(
        ctx.session,
        tenant_id=ctx.tenant_id,
        actor_user_id=ctx.principal.user_id,
        action="admin.user.login_reset",
        entity_type="profile",
        entity_id=user_id,
        after_data={"email": username},
        request=request,
    )
    await ctx.session.commit()
    return {"login_username": username, "status": "updated"}



@router.get("/admin/jobs")
async def admin_jobs(ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await require_admin_role(ctx)
    result = await ctx.session.execute(select(notification_outbox).where(or_(notification_outbox.c.status == "pending", notification_outbox.c.status == "failed")).order_by(notification_outbox.c.available_at.asc()).limit(200))
    return page(rows_to_list(result.mappings().all()), 1, 200)


@router.get("/admin/integrations/health")
async def integrations_health() -> dict[str, Any]:
    settings = get_settings()
    return {
        "firebase": {"configured": bool(settings.firebase_project_id and settings.firebase_credentials_json_path)},
        "whatsapp": {"configured": bool(settings.whatsapp_enabled and settings.whatsapp_access_token)},
        "email": {"configured": bool(settings.email_enabled and settings.smtp_host and settings.smtp_from)},
        "payments": {"configured": False},
    }


@router.get("/admin/audit-logs")
async def admin_audit_logs(ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    await require_admin_role(ctx)
    result = await ctx.session.execute(select(audit_logs).where(audit_logs.c.tenant_id == ctx.tenant_id).order_by(audit_logs.c.created_at.desc()).limit(200))
    return page(rows_to_list(result.mappings().all()), 1, 200)


@router.get("/admin/metrics")
async def admin_metrics(ctx: RequestContext = Depends(get_context)) -> dict[str, Any]:
    visible_patient_ids = select(patients.c.id).where(await patient_access_condition(ctx), patients.c.status != 'inactive')
    patient_count = await ctx.session.scalar(
        select(func.count()).select_from(patients).where(patients.c.id.in_(visible_patient_ids))
    )
    medication_count = await ctx.session.scalar(
        select(func.count()).select_from(medications).where(
            medications.c.tenant_id == ctx.tenant_id,
            medications.c.active.is_(True),
            medications.c.patient_id.in_(visible_patient_ids),
        )
    )
    incident_count = await ctx.session.scalar(
        select(func.count())
        .select_from(incidents)
        .join(dose_occurrences, dose_occurrences.c.id == incidents.c.occurrence_id)
        .where(
            incidents.c.tenant_id == ctx.tenant_id,
            dose_occurrences.c.patient_id.in_(visible_patient_ids),
            text("incidents.status IN ('open'::incident_status, 'acknowledged'::incident_status)"),
        )
    )
    return {"patients": patient_count or 0, "medications": medication_count or 0, "open_incidents": incident_count or 0, "version": get_settings().app_version}
