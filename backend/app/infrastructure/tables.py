from sqlalchemy import (
    BigInteger,
    Boolean,
    Column,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    MetaData,
    Numeric,
    String,
    Table,
    Text,
    Time,
    UniqueConstraint,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID, ENUM
from sqlalchemy.sql import func

metadata = MetaData()

_uuid = UUID(as_uuid=True)
_ts = DateTime(timezone=True)
_tenant_type = ENUM(
    'family',
    'organization',
    name='tenant_type',
    create_type=False,
)
_membership_role = ENUM(
    'owner',
    'admin',
    'caregiver',
    'family_member',
    'patient',
    'viewer',
    name='membership_role',
    create_type=False,
)
_dose_status = ENUM(
    'scheduled',
    'confirmed',
    'overdue',
    'missed',
    'skipped',
    'cancelled',
    name='dose_status',
    create_type=False,
)
_incident_status = ENUM(
    'open',
    'acknowledged',
    'resolved',
    'exhausted',
    name='incident_status',
    create_type=False,
)


def timestamps() -> list[Column]:
    return [
        Column("created_at", _ts, nullable=False, server_default=func.now()),
        Column("updated_at", _ts, nullable=False, server_default=func.now()),
    ]


tenants = Table(
    "tenants",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("type", _tenant_type, nullable=False, default="family"),
    Column("name", Text, nullable=False),
    Column("slug", Text, nullable=False, unique=True),
    Column("status", Text, nullable=False, default="active"),
    Column("plan_code", Text, nullable=False, default="free"),
    Column("timezone_default", Text, nullable=False, default="UTC"),
    *timestamps(),
)

profiles = Table(
    "profiles",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("full_name", Text, nullable=False),
    Column("phone", Text),
    Column("locale", Text, nullable=False, default="es"),
    Column("avatar_path", Text),
    Column("status", Text, nullable=False, default="active"),
    *timestamps(),
)

tenant_memberships = Table(
    "tenant_memberships",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("user_id", _uuid, ForeignKey("profiles.id", ondelete="CASCADE"), nullable=False),
    Column("role", _membership_role, nullable=False),
    Column("status", Text, nullable=False, default="active"),
    Column("invited_by", _uuid, ForeignKey("profiles.id")),
    Column("joined_at", _ts),
    *timestamps(),
    UniqueConstraint("tenant_id", "user_id"),
)

patients = Table(
    "patients",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("user_id", _uuid, ForeignKey("profiles.id")),
    Column("first_name", Text, nullable=False),
    Column("last_name", Text, nullable=False),
    Column("birth_date", Date),
    Column("timezone", Text, nullable=False),
    Column("locale", Text, nullable=False, default="es"),
    Column("avatar_path", Text),
    Column("phone", Text),
    Column("accessibility_settings", JSONB, nullable=False, default=dict),
    Column("status", Text, nullable=False, default="active"),
    *timestamps(),
)

patient_caregivers = Table(
    "patient_caregivers",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("patient_id", _uuid, ForeignKey("patients.id", ondelete="CASCADE"), nullable=False),
    Column("membership_id", _uuid, ForeignKey("tenant_memberships.id", ondelete="CASCADE"), nullable=False),
    Column("priority", Integer, nullable=False, default=1),
    Column("receives_alerts", Boolean, nullable=False, default=True),
    Column("can_edit_medications", Boolean, nullable=False, default=False),
    Column("can_confirm_on_behalf", Boolean, nullable=False, default=False),
    Column("active", Boolean, nullable=False, default=True),
    Column("created_at", _ts, nullable=False, server_default=func.now()),
    UniqueConstraint("patient_id", "membership_id"),
)

medications = Table(
    "medications",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("patient_id", _uuid, ForeignKey("patients.id", ondelete="CASCADE"), nullable=False),
    Column("name", Text, nullable=False),
    Column("strength", Text),
    Column("pharmaceutical_form", Text),
    Column("instructions", Text),
    Column("photo_path", Text),
    Column("color", Text),
    Column("shape", Text),
    Column("inventory_count", Numeric),
    Column("inventory_unit", Text),
    Column("start_date", Date, nullable=False),
    Column("end_date", Date),
    Column("active", Boolean, nullable=False, default=True),
    *timestamps(),
)

medication_schedules = Table(
    "medication_schedules",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("medication_id", _uuid, ForeignKey("medications.id", ondelete="CASCADE"), nullable=False),
    Column("timezone", Text, nullable=False),
    Column("recurrence_type", Text, nullable=False),
    Column("recurrence_rule", JSONB, nullable=False, default=dict),
    Column("local_time", Time, nullable=False),
    Column("valid_from", Date, nullable=False),
    Column("valid_until", Date),
    Column("grace_minutes", Integer, nullable=False, default=0),
    Column("version", Integer, nullable=False, default=1),
    Column("active", Boolean, nullable=False, default=True),
    *timestamps(),
)

dose_occurrences = Table(
    "dose_occurrences",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("schedule_id", _uuid, ForeignKey("medication_schedules.id", ondelete="RESTRICT"), nullable=False),
    Column("patient_id", _uuid, ForeignKey("patients.id", ondelete="CASCADE"), nullable=False),
    Column("medication_id", _uuid, ForeignKey("medications.id", ondelete="RESTRICT"), nullable=False),
    Column("scheduled_at_utc", _ts, nullable=False),
    Column("scheduled_local_date", Date, nullable=False),
    Column("status", _dose_status, nullable=False, default="scheduled"),
    Column("confirmed_at", _ts),
    Column("delay_seconds", Integer),
    Column("source", Text, nullable=False, default="scheduler"),
    Column("version", Integer, nullable=False, default=1),
    *timestamps(),
    UniqueConstraint("schedule_id", "scheduled_at_utc"),
)

dose_confirmations = Table(
    "dose_confirmations",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("occurrence_id", _uuid, ForeignKey("dose_occurrences.id", ondelete="CASCADE"), nullable=False),
    Column("patient_id", _uuid, ForeignKey("patients.id", ondelete="CASCADE"), nullable=False),
    Column("confirmed_by_user_id", _uuid, ForeignKey("profiles.id")),
    Column("device_id", _uuid),
    Column("confirmation_method", Text, nullable=False),
    Column("confirmed_at_client", _ts, nullable=False),
    Column("received_at_server", _ts, nullable=False, server_default=func.now()),
    Column("latitude", Numeric),
    Column("longitude", Numeric),
    Column("battery_percent", Integer),
    Column("note", Text),
    Column("idempotency_key", Text, nullable=False),
    Column("created_at", _ts, nullable=False, server_default=func.now()),
    UniqueConstraint("tenant_id", "idempotency_key"),
)

escalation_policies = Table(
    "escalation_policies",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("patient_id", _uuid, ForeignKey("patients.id", ondelete="CASCADE"), nullable=False),
    Column("name", Text, nullable=False),
    Column("start_after_minutes", Integer, nullable=False, default=10),
    Column("close_on_confirmation", Boolean, nullable=False, default=True),
    Column("active", Boolean, nullable=False, default=True),
    *timestamps(),
)

escalation_steps = Table(
    "escalation_steps",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("policy_id", _uuid, ForeignKey("escalation_policies.id", ondelete="CASCADE"), nullable=False),
    Column("step_order", Integer, nullable=False),
    Column("delay_from_previous_minutes", Integer, nullable=False),
    Column("channel", Text, nullable=False),
    Column("recipient_membership_id", _uuid, ForeignKey("tenant_memberships.id"), nullable=False),
    Column("template_code", Text, nullable=False),
    Column("max_attempts", Integer, nullable=False, default=3),
)

incidents = Table(
    "incidents",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("occurrence_id", _uuid, ForeignKey("dose_occurrences.id", ondelete="CASCADE"), nullable=False),
    Column("policy_id", _uuid, ForeignKey("escalation_policies.id")),
    Column("status", _incident_status, nullable=False, default="open"),
    Column("opened_at", _ts, nullable=False, server_default=func.now()),
    Column("acknowledged_at", _ts),
    Column("acknowledged_by", _uuid, ForeignKey("profiles.id")),
    Column("closed_at", _ts),
    Column("close_reason", Text),
    Column("current_step", Integer, nullable=False, default=0),
    *timestamps(),
)

notification_outbox = Table(
    "notification_outbox",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("event_type", Text, nullable=False),
    Column("aggregate_type", Text, nullable=False),
    Column("aggregate_id", _uuid, nullable=False),
    Column("payload", JSONB, nullable=False),
    Column("status", Text, nullable=False, default="pending"),
    Column("available_at", _ts, nullable=False, server_default=func.now()),
    Column("attempts", Integer, nullable=False, default=0),
    Column("last_error", Text),
    *timestamps(),
)

notification_deliveries = Table(
    "notification_deliveries",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("outbox_id", _uuid, ForeignKey("notification_outbox.id", ondelete="CASCADE"), nullable=False),
    Column("channel", Text, nullable=False),
    Column("recipient", Text, nullable=False),
    Column("provider", Text, nullable=False),
    Column("provider_message_id", Text),
    Column("status", Text, nullable=False),
    Column("attempted_at", _ts, nullable=False, server_default=func.now()),
    Column("delivered_at", _ts),
    Column("error_code", Text),
    Column("error_detail_sanitized", Text),
)

notifications = Table(
    "notifications",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("user_id", _uuid, ForeignKey("profiles.id", ondelete="CASCADE"), nullable=False),
    Column("title", Text, nullable=False),
    Column("body", Text, nullable=False),
    Column("read_at", _ts),
    Column("created_at", _ts, nullable=False, server_default=func.now()),
)

devices = Table(
    "devices",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("user_id", _uuid, ForeignKey("profiles.id", ondelete="CASCADE"), nullable=False),
    Column("platform", Text, nullable=False),
    Column("push_token", Text),
    Column("device_name", Text),
    Column("last_seen_at", _ts, nullable=False, server_default=func.now()),
    Column("created_at", _ts, nullable=False, server_default=func.now()),
)

reports = Table(
    "reports",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("requested_by", _uuid, ForeignKey("profiles.id"), nullable=False),
    Column("report_type", Text, nullable=False),
    Column("parameters", JSONB, nullable=False),
    Column("status", Text, nullable=False, default="completed"),
    Column("file_path", Text),
    *timestamps(),
)

audit_logs = Table(
    "audit_logs",
    metadata,
    Column("id", BigInteger, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="SET NULL")),
    Column("actor_user_id", _uuid, ForeignKey("profiles.id", ondelete="SET NULL")),
    Column("action", Text, nullable=False),
    Column("entity_type", Text, nullable=False),
    Column("entity_id", _uuid),
    Column("before_data", JSONB),
    Column("after_data", JSONB),
    Column("ip_hash", Text),
    Column("user_agent", Text),
    Column("created_at", _ts, nullable=False, server_default=func.now()),
)

app_settings = Table(
    "app_settings",
    metadata,
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), primary_key=True),
    Column("settings", JSONB, nullable=False, default=dict),
    Column("updated_at", _ts, nullable=False, server_default=func.now()),
)

invitations = Table(
    "invitations",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("tenant_id", _uuid, ForeignKey("tenants.id", ondelete="CASCADE"), nullable=False),
    Column("email", Text, nullable=False),
    Column("role", _membership_role, nullable=False),
    Column("token", Text, nullable=False, unique=True),
    Column("status", Text, nullable=False, default="pending"),
    Column("created_by", _uuid, ForeignKey("profiles.id"), nullable=False),
    Column("accepted_by", _uuid, ForeignKey("profiles.id")),
    Column("created_at", _ts, nullable=False, server_default=func.now()),
    Column("accepted_at", _ts),
)

webhook_events = Table(
    "webhook_events",
    metadata,
    Column("id", _uuid, primary_key=True),
    Column("provider", Text, nullable=False),
    Column("provider_event_id", Text, nullable=False),
    Column("payload", JSONB, nullable=False),
    Column("processed_at", _ts),
    Column("created_at", _ts, nullable=False, server_default=func.now()),
    UniqueConstraint("provider", "provider_event_id"),
)
