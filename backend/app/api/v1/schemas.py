from datetime import date, datetime, time
from decimal import Decimal
from typing import Any, Literal
from uuid import UUID
from pydantic import BaseModel, ConfigDict, EmailStr, Field


class Model(BaseModel):
    model_config = ConfigDict(extra="forbid")


class LoginIn(Model):
    username: str = Field(min_length=1)
    password: str = Field(min_length=1)
    tenant_id: UUID | None = None


class AdminUserIn(Model):
    full_name: str = Field(min_length=2)
    email: EmailStr
    phone: str | None = None
    password: str = Field(min_length=6)
    role: Literal["admin", "caregiver", "family_member", "patient", "viewer"] = "family_member"




class AdminUserLoginPatch(Model):
    email: EmailStr
    password: str = Field(min_length=6)

class TenantIn(Model):
    name: str = Field(min_length=2)
    slug: str = Field(min_length=2, pattern=r"^[a-z0-9-]+$")
    type: Literal["family", "organization"] = "family"
    timezone_default: str = "UTC"


class TenantPatch(Model):
    name: str | None = None
    status: str | None = None
    plan_code: str | None = None
    timezone_default: str | None = None


class InvitationIn(Model):
    email: EmailStr
    role: Literal["admin", "caregiver", "family_member", "patient", "viewer"] = "family_member"


class MemberPatch(Model):
    role: Literal["owner", "admin", "caregiver", "family_member", "patient", "viewer"] | None = None
    status: Literal["active", "inactive"] | None = None


class PatientIn(Model):
    first_name: str = Field(min_length=1)
    last_name: str = Field(min_length=1)
    birth_date: date | None = None
    timezone: str = "UTC"
    locale: str = "es"
    phone: str | None = None
    accessibility_settings: dict[str, Any] = Field(default_factory=dict)


class PatientPatch(Model):
    first_name: str | None = None
    last_name: str | None = None
    birth_date: date | None = None
    timezone: str | None = None
    locale: str | None = None
    phone: str | None = None
    accessibility_settings: dict[str, Any] | None = None
    status: str | None = None


class CaregiverIn(Model):
    membership_id: UUID
    priority: int = Field(default=1, gt=0)
    receives_alerts: bool = True
    can_edit_medications: bool = False
    can_confirm_on_behalf: bool = False


class CaregiverPatch(Model):
    priority: int | None = Field(default=None, gt=0)
    receives_alerts: bool | None = None
    can_edit_medications: bool | None = None
    can_confirm_on_behalf: bool | None = None
    active: bool | None = None


class MedicationIn(Model):
    name: str = Field(min_length=1)
    strength: str | None = None
    pharmaceutical_form: str | None = None
    instructions: str | None = None
    color: str | None = None
    shape: str | None = None
    inventory_count: Decimal | None = None
    inventory_unit: str | None = None
    start_date: date
    end_date: date | None = None


class MedicationPatch(Model):
    name: str | None = None
    strength: str | None = None
    pharmaceutical_form: str | None = None
    instructions: str | None = None
    color: str | None = None
    shape: str | None = None
    inventory_count: Decimal | None = None
    inventory_unit: str | None = None
    start_date: date | None = None
    end_date: date | None = None
    active: bool | None = None


class ScheduleIn(Model):
    timezone: str = "UTC"
    recurrence_type: Literal["daily", "weekly", "custom"] = "daily"
    recurrence_rule: dict[str, Any] = Field(default_factory=dict)
    local_time: time
    valid_from: date
    valid_until: date | None = None
    grace_minutes: int = Field(default=0, ge=0)


class SchedulePatch(Model):
    timezone: str | None = None
    recurrence_type: Literal["daily", "weekly", "custom"] | None = None
    recurrence_rule: dict[str, Any] | None = None
    local_time: time | None = None
    valid_from: date | None = None
    valid_until: date | None = None
    grace_minutes: int | None = Field(default=None, ge=0)
    active: bool | None = None


class ConfirmDoseIn(Model):
    confirmed_at_client: datetime
    device_id: UUID | None = None
    method: str = "manual"
    battery_percent: int | None = Field(default=None, ge=0, le=100)
    location: dict[str, Decimal] | None = None
    note: str | None = None


class SkipDoseIn(Model):
    reason: str | None = None


class EscalationStepIn(Model):
    step_order: int = Field(gt=0)
    delay_from_previous_minutes: int = Field(ge=0)
    channel: Literal["push", "email", "whatsapp"]
    recipient_membership_id: UUID
    template_code: str = "missed_dose_alert"
    max_attempts: int = Field(default=3, gt=0)


class EscalationPolicyIn(Model):
    name: str = "Política principal"
    start_after_minutes: int = Field(default=10, ge=0)
    close_on_confirmation: bool = True
    active: bool = True
    steps: list[EscalationStepIn] = Field(default_factory=list)


class AcknowledgeIn(Model):
    note: str | None = None


class ResolveIn(Model):
    close_reason: str = "resolved_by_caregiver"


class DeviceIn(Model):
    platform: Literal["android", "ios", "web"]
    push_token: str | None = None
    device_name: str | None = None


class ReportIn(Model):
    report_type: Literal["compliance", "incidents", "daily_summary"] = "compliance"
    parameters: dict[str, Any] = Field(default_factory=dict)


class SettingsPatch(Model):
    settings: dict[str, Any]


class WebhookIn(Model):
    provider_event_id: str
    payload: dict[str, Any]
