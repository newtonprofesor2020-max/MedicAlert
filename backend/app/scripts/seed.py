from __future__ import annotations

import asyncio
import uuid
from datetime import UTC, date, datetime, time, timedelta
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy import select, text

from app.core.security import DEMO_OWNER_ID, DEMO_TENANT_ID
from app.infrastructure.database import AsyncSessionLocal
from app.infrastructure.tables import (
    app_settings,
    dose_occurrences,
    escalation_policies,
    escalation_steps,
    medications,
    medication_schedules,
    patients,
    profiles,
    tenant_memberships,
    tenants,
)

DEMO_MEMBERSHIP_ID = uuid.UUID("22222222-2222-2222-2222-222222222222")
DEMO_PATIENT_ID = uuid.UUID("33333333-3333-3333-3333-333333333333")
DEMO_MEDICATION_ID = uuid.UUID("44444444-4444-4444-4444-444444444444")
DEMO_SCHEDULE_ID = uuid.UUID("55555555-5555-5555-5555-555555555555")
DEMO_POLICY_ID = uuid.UUID("66666666-6666-6666-6666-666666666666")


def utcnow() -> datetime:
    return datetime.now(UTC)


async def seed() -> None:
    async with AsyncSessionLocal() as session:
        await session.execute(
            pg_insert(tenants)
            .values(
                id=DEMO_TENANT_ID,
                type=text("'family'::tenant_type"),
                name="Familia Demo",
                slug="familia-demo",
                status="active",
                plan_code="family_plus",
                timezone_default="America/Lima",
            )
            .on_conflict_do_nothing(index_elements=["id"])
        )
        await session.execute(
            pg_insert(profiles)
            .values(id=DEMO_OWNER_ID, full_name="Demo Owner", phone="+51993448554", locale="es", status="active")
            .on_conflict_do_update(index_elements=["id"], set_={"full_name": "Demo Owner", "status": "active"})
        )
        await session.execute(
            pg_insert(tenant_memberships)
            .values(
                id=DEMO_MEMBERSHIP_ID,
                tenant_id=DEMO_TENANT_ID,
                user_id=DEMO_OWNER_ID,
                role=text("'owner'::membership_role"),
                status="active",
                joined_at=utcnow(),
            )
            .on_conflict_do_nothing(index_elements=["tenant_id", "user_id"])
        )
        await session.execute(
            pg_insert(patients)
            .values(
                id=DEMO_PATIENT_ID,
                tenant_id=DEMO_TENANT_ID,
                first_name="Elena",
                last_name="Ramírez",
                birth_date=date(1952, 5, 16),
                timezone="America/Lima",
                locale="es",
                phone="+51999999999",
                accessibility_settings={"large_text": True, "voice": True, "high_contrast": True},
                status="active",
            )
            .on_conflict_do_update(index_elements=["id"], set_={"status": "active"})
        )
        await session.execute(
            pg_insert(medications)
            .values(
                id=DEMO_MEDICATION_ID,
                tenant_id=DEMO_TENANT_ID,
                patient_id=DEMO_PATIENT_ID,
                name="Metformina",
                strength="850 mg",
                pharmaceutical_form="tableta",
                instructions="Tomar con alimentos. Confirmar solo después de la toma.",
                color="blanco",
                shape="ovalada",
                inventory_count=30,
                inventory_unit="tabletas",
                start_date=date.today(),
                active=True,
            )
            .on_conflict_do_update(index_elements=["id"], set_={"active": True})
        )
        await session.execute(
            pg_insert(medication_schedules)
            .values(
                id=DEMO_SCHEDULE_ID,
                tenant_id=DEMO_TENANT_ID,
                medication_id=DEMO_MEDICATION_ID,
                timezone="America/Lima",
                recurrence_type="daily",
                recurrence_rule={},
                local_time=time(9, 0),
                valid_from=date.today(),
                grace_minutes=15,
                active=True,
            )
            .on_conflict_do_update(index_elements=["id"], set_={"active": True})
        )
        for day in range(0, 7):
            scheduled = datetime.combine(date.today() + timedelta(days=day), time(14, 0), tzinfo=UTC)
            await session.execute(
                pg_insert(dose_occurrences)
                .values(
                    id=uuid.uuid5(DEMO_SCHEDULE_ID, scheduled.isoformat()),
                    tenant_id=DEMO_TENANT_ID,
                    schedule_id=DEMO_SCHEDULE_ID,
                    patient_id=DEMO_PATIENT_ID,
                    medication_id=DEMO_MEDICATION_ID,
                    scheduled_at_utc=scheduled,
                    scheduled_local_date=scheduled.date(),
                    status=text("'scheduled'::dose_status"),
                    source="seed",
                )
                .on_conflict_do_nothing(index_elements=["schedule_id", "scheduled_at_utc"])
            )
        await session.execute(
            pg_insert(escalation_policies)
            .values(
                id=DEMO_POLICY_ID,
                tenant_id=DEMO_TENANT_ID,
                patient_id=DEMO_PATIENT_ID,
                name="Avisar al familiar tras 15 minutos",
                start_after_minutes=15,
                close_on_confirmation=True,
                active=True,
            )
            .on_conflict_do_nothing(index_elements=["id"])
        )
        await session.execute(
            pg_insert(escalation_steps)
            .values(
                id=uuid.UUID("77777777-7777-7777-7777-777777777777"),
                tenant_id=DEMO_TENANT_ID,
                policy_id=DEMO_POLICY_ID,
                step_order=1,
                delay_from_previous_minutes=0,
                channel="push",
                recipient_membership_id=DEMO_MEMBERSHIP_ID,
                template_code="missed_dose_alert",
                max_attempts=3,
            )
            .on_conflict_do_nothing(index_elements=["policy_id", "step_order"])
        )
        await session.execute(
            pg_insert(app_settings)
            .values(
                tenant_id=DEMO_TENANT_ID,
                settings={"language": "es", "theme": "system", "alarm_window_days": 14},
            )
            .on_conflict_do_update(index_elements=["tenant_id"], set_={"settings": {"language": "es", "theme": "system", "alarm_window_days": 14}})
        )
        await session.commit()
    print("MedGuardian seed aplicado correctamente.")


if __name__ == "__main__":
    asyncio.run(seed())
