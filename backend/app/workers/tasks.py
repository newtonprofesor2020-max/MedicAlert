from __future__ import annotations

import os
import uuid
from datetime import UTC, datetime, timedelta
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

from sqlalchemy import insert, select, text, update
from sqlalchemy.dialects.postgresql import insert as pg_insert

from app.infrastructure.sync_database import SyncSessionLocal
from app.infrastructure.tables import (
    app_settings,
    dose_occurrences,
    escalation_policies,
    incidents,
    medication_schedules,
    medications,
    notification_deliveries,
    notification_outbox,
    patients,
)
from app.workers.celery_app import celery_app


RELATIVES_SETTINGS_KEY = "patient_relatives"


def utcnow() -> datetime:
    return datetime.now(UTC)


def _env_bool(name: str, default: bool = False) -> bool:
    value = os.getenv(name)
    if value is None:
        return default
    return value.strip().lower() in {"1", "true", "yes", "y", "on"}


def _normalize_whatsapp_number(value: object) -> str:
    digits = "".join(ch for ch in str(value or "") if ch.isdigit())
    if digits.startswith("00"):
        digits = digits[2:]
    return digits


def _configured_fallback_recipient() -> str:
    return _normalize_whatsapp_number(os.getenv("ULTRAMSG_TO") or os.getenv("ULTRAMSG_PHONE") or "")


def _relative_recipients_for_patient(session, tenant_id, patient_id) -> list[str]:
    result = session.execute(select(app_settings.c.settings).where(app_settings.c.tenant_id == tenant_id))
    settings = result.scalar_one_or_none() or {}
    if not isinstance(settings, dict):
        settings = {}

    relatives_by_patient = settings.get(RELATIVES_SETTINGS_KEY, {})
    if not isinstance(relatives_by_patient, dict):
        relatives_by_patient = {}

    relatives = relatives_by_patient.get(str(patient_id), [])
    if not isinstance(relatives, list):
        relatives = []

    normalized_items = []
    for item in relatives:
        if not isinstance(item, dict):
            continue
        if item.get("active") is False:
            continue
        if item.get("receives_alerts") is False:
            continue
        whatsapp = _normalize_whatsapp_number(item.get("whatsapp"))
        if len(whatsapp) < 8:
            continue
        try:
            priority = int(item.get("priority") or 9999)
        except (TypeError, ValueError):
            priority = 9999
        normalized_items.append((priority, whatsapp))

    normalized_items.sort(key=lambda item: item[0])
    recipients = []
    seen = set()
    for _priority, whatsapp in normalized_items:
        if whatsapp in seen:
            continue
        seen.add(whatsapp)
        recipients.append(whatsapp)

    if recipients:
        return recipients

    fallback = _configured_fallback_recipient()
    return [fallback] if fallback else []


@celery_app.task(name="app.workers.tasks.mark_missed_and_open_incidents")
def mark_missed_and_open_incidents() -> dict[str, int]:
    """Mark overdue dose occurrences as missed and notify relatives by WhatsApp.

    The demo WhatsApp provider is UltraMsg. Relatives are read from app_settings
    under patient_relatives so this patch does not need a database migration.
    """
    opened = 0
    marked = 0
    whatsapp_sent = 0
    whatsapp_failed = 0
    whatsapp_recipients = 0

    with SyncSessionLocal() as session:
        result = session.execute(
            select(
                dose_occurrences,
                medication_schedules.c.grace_minutes.label("schedule_grace_minutes"),
            )
            .join(medication_schedules, medication_schedules.c.id == dose_occurrences.c.schedule_id)
            .where(
                text("dose_occurrences.status IN ('scheduled'::dose_status, 'overdue'::dose_status)"),
                dose_occurrences.c.scheduled_at_utc < utcnow(),
            )
            .limit(200)
        )

        for row in result.mappings().all():
            occurrence = dict(row)
            now = utcnow()
            grace_minutes = int(occurrence.get("schedule_grace_minutes") or 0)
            missed_after = occurrence["scheduled_at_utc"] + timedelta(minutes=grace_minutes)

            if now < missed_after:
                if str(occurrence.get("status")) != "overdue":
                    session.execute(
                        update(dose_occurrences)
                        .where(dose_occurrences.c.id == occurrence["id"])
                        .values(status=text("'overdue'::dose_status"), updated_at=now)
                    )
                continue

            session.execute(
                update(dose_occurrences)
                .where(dose_occurrences.c.id == occurrence["id"])
                .values(status=text("'missed'::dose_status"), updated_at=now)
            )
            marked += 1

            policy_result = session.execute(
                select(escalation_policies).where(
                    escalation_policies.c.tenant_id == occurrence["tenant_id"],
                    escalation_policies.c.patient_id == occurrence["patient_id"],
                    escalation_policies.c.active.is_(True),
                ).limit(1)
            )
            policy = policy_result.mappings().first()
            policy_id = policy["id"] if policy else None
            incident_id = uuid.uuid4()

            incident_stmt = (
                pg_insert(incidents)
                .values(
                    id=incident_id,
                    tenant_id=occurrence["tenant_id"],
                    occurrence_id=occurrence["id"],
                    policy_id=policy_id,
                    status=text("'open'::incident_status"),
                    opened_at=now,
                    current_step=0,
                    updated_at=now,
                )
                .on_conflict_do_nothing(
                    index_elements=["occurrence_id"],
                    index_where=text("status IN ('open'::incident_status, 'acknowledged'::incident_status)"),
                )
            )
            insert_result = session.execute(incident_stmt)

            if insert_result.rowcount:
                outbox_id = uuid.uuid4()
                outbox_payload = {
                    "occurrence_id": str(occurrence["id"]),
                    "patient_id": str(occurrence["patient_id"]),
                }
                session.execute(
                    insert(notification_outbox).values(
                        id=outbox_id,
                        tenant_id=occurrence["tenant_id"],
                        event_type="dose.missed",
                        aggregate_type="incident",
                        aggregate_id=incident_id,
                        payload=outbox_payload,
                        status="pending",
                        updated_at=now,
                    )
                )
                opened += 1

                item_for_whatsapp = {
                    "id": outbox_id,
                    "tenant_id": occurrence["tenant_id"],
                    "event_type": "dose.missed",
                    "payload": outbox_payload,
                    "attempts": 0,
                }
                message = _build_missed_dose_message(session, item_for_whatsapp)
                recipients = _relative_recipients_for_patient(
                    session,
                    occurrence["tenant_id"],
                    occurrence["patient_id"],
                )
                sent_any = False
                last_error = None
                whatsapp_recipients += len(recipients)

                if not recipients:
                    last_error = "no_whatsapp_recipients"

                for recipient in recipients:
                    sent, error_code, detail, resolved_recipient = _send_ultramsg_whatsapp(message, to_override=recipient)
                    delivery_recipient = resolved_recipient or recipient or "configured-caregiver"
                    session.execute(
                        insert(notification_deliveries).values(
                            id=uuid.uuid4(),
                            tenant_id=occurrence["tenant_id"],
                            outbox_id=outbox_id,
                            channel="whatsapp",
                            recipient=delivery_recipient,
                            provider="ultramsg",
                            status="sent" if sent else "failed",
                            provider_message_id=None,
                            error_code=error_code,
                            error_detail_sanitized=detail if not sent else None,
                            delivered_at=now if sent else None,
                        )
                    )
                    if sent:
                        sent_any = True
                        whatsapp_sent += 1
                    else:
                        whatsapp_failed += 1
                        last_error = error_code

                session.execute(
                    update(notification_outbox)
                    .where(notification_outbox.c.id == outbox_id)
                    .values(
                        status="sent" if sent_any else "failed",
                        attempts=max(1, len(recipients)),
                        last_error=None if sent_any else last_error,
                        updated_at=now,
                    )
                )

        session.commit()

    return {
        "marked_missed": marked,
        "incidents_opened": opened,
        "whatsapp_sent": whatsapp_sent,
        "whatsapp_failed": whatsapp_failed,
        "whatsapp_recipients": whatsapp_recipients,
    }


def _build_missed_dose_message(session, item: dict) -> str:
    payload = item.get("payload") or {}
    occurrence_id = payload.get("occurrence_id")
    if not occurrence_id:
        return "🚨 Alerta MedicAlert: un paciente no confirmó una toma de medicamento. Por favor verificar."

    result = session.execute(
        select(
            dose_occurrences.c.scheduled_at_utc,
            patients.c.first_name.label("patient_first_name"),
            patients.c.last_name.label("patient_last_name"),
            medications.c.name.label("medication_name"),
            medications.c.strength.label("medication_strength"),
            medications.c.pharmaceutical_form.label("medication_form"),
            medications.c.instructions.label("medication_instructions"),
            medication_schedules.c.local_time.label("schedule_local_time"),
            medication_schedules.c.timezone.label("schedule_timezone"),
        )
        .select_from(
            dose_occurrences
            .join(patients, patients.c.id == dose_occurrences.c.patient_id)
            .join(medications, medications.c.id == dose_occurrences.c.medication_id)
            .join(medication_schedules, medication_schedules.c.id == dose_occurrences.c.schedule_id)
        )
        .where(dose_occurrences.c.id == uuid.UUID(str(occurrence_id)))
        .limit(1)
    )
    row = result.mappings().first()
    if not row:
        return "🚨 Alerta MedicAlert: un paciente no confirmó una toma de medicamento. Por favor verificar."

    data = dict(row)
    patient_name = f"{data.get('patient_first_name') or ''} {data.get('patient_last_name') or ''}".strip() or "Paciente"
    medication = data.get("medication_name") or "medicamento"
    strength = data.get("medication_strength") or ""
    form = data.get("medication_form") or ""
    presentation = " ".join(part for part in [strength, form] if part).strip()
    local_time = data.get("schedule_local_time")
    timezone = data.get("schedule_timezone") or ""
    instructions = data.get("medication_instructions") or ""

    lines = [
        "🚨 ALERTA MEDICALERT 🚨",
        f"{patient_name} no confirmó la toma de {medication.upper()}{(' ' + presentation) if presentation else ''}.",
    ]
    if local_time:
        lines.append(f"Hora programada: {str(local_time)[:5]} {timezone}".strip())
    if instructions:
        lines.append(f"Indicaciones: {instructions}")
    lines.append("Por favor verificar al paciente.")
    return "\n".join(lines)


def _send_ultramsg_whatsapp(message: str, *, to_override: str | None = None) -> tuple[bool, str | None, str | None, str | None]:
    """Send a WhatsApp message through UltraMsg for local/demo testing.

    Required env vars in celery-worker:
      ULTRAMSG_ENABLED=true
      ULTRAMSG_INSTANCE_ID=instanceXXXXX
      ULTRAMSG_TOKEN=your_token

    Recipients:
      1. Registered Parientes for the patient.
      2. Fallback ULTRAMSG_TO / ULTRAMSG_PHONE if there are no Parientes.
    """
    if not _env_bool("ULTRAMSG_ENABLED", False):
        return False, "ultramsg_disabled", "ULTRAMSG_ENABLED no está activo.", to_override

    instance_id = (os.getenv("ULTRAMSG_INSTANCE_ID") or "").strip().strip("/")
    token = (os.getenv("ULTRAMSG_TOKEN") or "").strip()
    to = _normalize_whatsapp_number(to_override or os.getenv("ULTRAMSG_TO") or os.getenv("ULTRAMSG_PHONE") or "")
    base_url = (os.getenv("ULTRAMSG_BASE_URL") or "https://api.ultramsg.com").strip().rstrip("/")

    if not instance_id or not token or not to:
        return False, "ultramsg_missing_config", "Faltan ULTRAMSG_INSTANCE_ID, ULTRAMSG_TOKEN o destinatario WhatsApp.", to or None

    url = f"{base_url}/{instance_id}/messages/chat"
    payload = urlencode({"token": token, "to": to, "body": message}).encode("utf-8")
    headers = {
        "Content-Type": "application/x-www-form-urlencoded",
        "User-Agent": "MedicAlert-UltraMsg-Test/1.0",
    }

    try:
        request = Request(url, data=payload, headers=headers, method="POST")
        with urlopen(request, timeout=20) as response:
            body = response.read(800).decode("utf-8", errors="replace")
            if 200 <= response.status < 300:
                return True, None, body[:300], to
            return False, f"http_{response.status}", body[:300], to
    except HTTPError as exc:
        body = exc.read(800).decode("utf-8", errors="replace") if exc.fp else str(exc)
        return False, f"http_{exc.code}", body[:300], to
    except URLError as exc:
        return False, "network_error", str(exc.reason)[:300], to
    except Exception as exc:  # noqa: BLE001
        return False, "unexpected_error", str(exc)[:300], to


def _parse_escalation_minutes() -> list[int]:
    """Return escalation reminder minutes after the first missed-dose alert.

    Example for testing:
      ULTRAMSG_ESCALATION_MINUTES=1,5,10

    In production you can use a calmer cadence such as:
      ULTRAMSG_ESCALATION_MINUTES=5,15,30
    """
    raw = (os.getenv("ULTRAMSG_ESCALATION_MINUTES") or "5,10,15").strip()
    minutes: list[int] = []
    for part in raw.replace(";", ",").split(","):
        part = part.strip()
        if not part:
            continue
        try:
            value = int(part)
        except ValueError:
            continue
        if value <= 0:
            continue
        if value not in minutes:
            minutes.append(value)
    minutes.sort()
    return minutes[:10]


def _build_escalation_message(session, item: dict, *, step: int, minutes_since_open: int) -> str:
    base_message = _build_missed_dose_message(session, item)
    header = [
        "⚠️ RECORDATORIO MEDICALERT ⚠️",
        f"Aviso #{step + 1}: han pasado {minutes_since_open} minuto(s) desde la alerta inicial.",
        "El paciente todavía no tiene confirmación registrada en el sistema.",
        "",
    ]
    return "\n".join(header) + base_message


def _send_whatsapp_to_recipients(
    session,
    *,
    tenant_id,
    outbox_id,
    message: str,
    recipients: list[str],
    now: datetime,
) -> tuple[int, int, str | None]:
    sent_count = 0
    failed_count = 0
    last_error = None

    if not recipients:
        return 0, 0, "no_whatsapp_recipients"

    for recipient in recipients:
        sent, error_code, detail, resolved_recipient = _send_ultramsg_whatsapp(message, to_override=recipient)
        delivery_recipient = resolved_recipient or recipient or "configured-caregiver"
        session.execute(
            insert(notification_deliveries).values(
                id=uuid.uuid4(),
                tenant_id=tenant_id,
                outbox_id=outbox_id,
                channel="whatsapp",
                recipient=delivery_recipient,
                provider="ultramsg",
                status="sent" if sent else "failed",
                provider_message_id=None,
                error_code=error_code,
                error_detail_sanitized=detail if not sent else None,
                delivered_at=now if sent else None,
            )
        )
        if sent:
            sent_count += 1
        else:
            failed_count += 1
            last_error = error_code

    return sent_count, failed_count, last_error


def _process_escalation_reminders(session) -> dict[str, int]:
    """Send repeated WhatsApp reminders for open incidents.

    No database migration is needed. We use incidents.current_step to remember
    the last reminder step already sent. The first missed-dose WhatsApp is sent
    when the incident is opened; these reminders start after the configured
    minutes in ULTRAMSG_ESCALATION_MINUTES.
    """
    if not _env_bool("ULTRAMSG_ESCALATION_ENABLED", True):
        return {
            "escalation_processed": 0,
            "escalation_sent": 0,
            "escalation_failed": 0,
            "escalation_recipients": 0,
        }

    levels = _parse_escalation_minutes()
    if not levels:
        return {
            "escalation_processed": 0,
            "escalation_sent": 0,
            "escalation_failed": 0,
            "escalation_recipients": 0,
        }

    now = utcnow()
    processed = 0
    sent_total = 0
    failed_total = 0
    recipients_total = 0

    result = session.execute(
        select(
            incidents.c.id.label("incident_id"),
            incidents.c.tenant_id,
            incidents.c.occurrence_id,
            incidents.c.opened_at,
            incidents.c.current_step,
            dose_occurrences.c.patient_id,
            dose_occurrences.c.status.label("occurrence_status"),
        )
        .join(dose_occurrences, dose_occurrences.c.id == incidents.c.occurrence_id)
        .where(text("incidents.status IN ('open'::incident_status, 'acknowledged'::incident_status)"))
        .order_by(incidents.c.opened_at.asc())
        .limit(200)
    )

    for row in result.mappings().all():
        incident = dict(row)
        try:
            current_step = int(incident.get("current_step") or 0)
        except (TypeError, ValueError):
            current_step = 0

        if current_step >= len(levels):
            continue

        opened_at = incident.get("opened_at")
        if not isinstance(opened_at, datetime):
            continue

        minutes_since_open = levels[current_step]
        due_at = opened_at + timedelta(minutes=minutes_since_open)
        if now < due_at:
            continue

        outbox_id = uuid.uuid4()
        next_step = current_step + 1
        payload = {
            "occurrence_id": str(incident["occurrence_id"]),
            "patient_id": str(incident["patient_id"]),
            "incident_id": str(incident["incident_id"]),
            "escalation_step": next_step,
            "minutes_since_open": minutes_since_open,
        }
        session.execute(
            insert(notification_outbox).values(
                id=outbox_id,
                tenant_id=incident["tenant_id"],
                event_type="dose.missed.escalation",
                aggregate_type="incident",
                aggregate_id=incident["incident_id"],
                payload=payload,
                status="pending",
                updated_at=now,
            )
        )

        recipients = _relative_recipients_for_patient(session, incident["tenant_id"], incident["patient_id"])
        recipients_total += len(recipients)
        item_for_message = {
            "id": outbox_id,
            "tenant_id": incident["tenant_id"],
            "event_type": "dose.missed.escalation",
            "payload": payload,
            "attempts": 0,
        }
        message = _build_escalation_message(
            session,
            item_for_message,
            step=next_step,
            minutes_since_open=minutes_since_open,
        )

        sent_count, failed_count, last_error = _send_whatsapp_to_recipients(
            session,
            tenant_id=incident["tenant_id"],
            outbox_id=outbox_id,
            message=message,
            recipients=recipients,
            now=now,
        )
        sent_total += sent_count
        failed_total += failed_count

        session.execute(
            update(notification_outbox)
            .where(notification_outbox.c.id == outbox_id)
            .values(
                status="sent" if sent_count else "failed",
                attempts=max(1, len(recipients)),
                last_error=None if sent_count else last_error,
                updated_at=now,
            )
        )
        session.execute(
            update(incidents)
            .where(incidents.c.id == incident["incident_id"])
            .values(current_step=next_step, updated_at=now)
        )
        processed += 1

    return {
        "escalation_processed": processed,
        "escalation_sent": sent_total,
        "escalation_failed": failed_total,
        "escalation_recipients": recipients_total,
    }


@celery_app.task(name="app.workers.tasks.process_notification_outbox")
def process_notification_outbox() -> dict[str, int]:
    """Process pending notification outbox items.

    V13 keeps this as fallback. The missed-dose task already sends immediately.
    """
    processed = 0
    whatsapp_sent = 0
    whatsapp_failed = 0

    with SyncSessionLocal() as session:
        result = session.execute(
            select(notification_outbox).where(
                notification_outbox.c.status == "pending",
                notification_outbox.c.available_at <= utcnow(),
            ).limit(100)
        )

        for row in result.mappings().all():
            item = dict(row)
            now = utcnow()
            payload = item.get("payload") or {}
            recipients = _relative_recipients_for_patient(
                session,
                item["tenant_id"],
                payload.get("patient_id"),
            ) if payload.get("patient_id") else []
            if not recipients:
                fallback = _configured_fallback_recipient()
                recipients = [fallback] if fallback else []

            message = _build_missed_dose_message(session, item) if item.get("event_type") == "dose.missed" else f"Alerta MedicAlert: evento {item.get('event_type') or 'notification'} pendiente."

            sent_any = False
            last_error = None
            if not recipients:
                last_error = "no_whatsapp_recipients"

            for recipient in recipients:
                sent, error_code, detail, resolved_recipient = _send_ultramsg_whatsapp(message, to_override=recipient)
                delivery_recipient = resolved_recipient or recipient or "configured-caregiver"
                session.execute(
                    insert(notification_deliveries).values(
                        id=uuid.uuid4(),
                        tenant_id=item["tenant_id"],
                        outbox_id=item["id"],
                        channel="whatsapp",
                        recipient=delivery_recipient,
                        provider="ultramsg",
                        status="sent" if sent else "failed",
                        provider_message_id=None,
                        error_code=error_code,
                        error_detail_sanitized=detail if not sent else None,
                        delivered_at=now if sent else None,
                    )
                )
                if sent:
                    sent_any = True
                    whatsapp_sent += 1
                else:
                    whatsapp_failed += 1
                    last_error = error_code

            session.execute(
                update(notification_outbox)
                .where(notification_outbox.c.id == item["id"])
                .values(
                    status="sent" if sent_any else "failed",
                    attempts=item["attempts"] + max(1, len(recipients)),
                    last_error=None if sent_any else last_error,
                    updated_at=now,
                )
            )
            processed += 1

        escalation = _process_escalation_reminders(session)
        session.commit()

    return {
        "processed": processed,
        "whatsapp_sent": whatsapp_sent,
        "whatsapp_failed": whatsapp_failed,
        **escalation,
    }
