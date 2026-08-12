"""initial schema

Revision ID: 0001_initial
Revises: 
Create Date: 2026-06-28
"""
from pathlib import Path
from alembic import op

revision = "0001_initial"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    schema_path = Path(__file__).resolve().parents[3] / "database" / "schema.sql"
    op.execute(schema_path.read_text(encoding="utf-8"))


def downgrade() -> None:
    op.execute(
        """
        drop table if exists audit_logs cascade;
        drop table if exists webhook_events cascade;
        drop table if exists invitations cascade;
        drop table if exists app_settings cascade;
        drop table if exists reports cascade;
        drop table if exists devices cascade;
        drop table if exists notifications cascade;
        drop table if exists notification_deliveries cascade;
        drop table if exists notification_outbox cascade;
        drop table if exists incidents cascade;
        drop table if exists escalation_steps cascade;
        drop table if exists escalation_policies cascade;
        drop table if exists dose_confirmations cascade;
        drop table if exists dose_occurrences cascade;
        drop table if exists medication_schedules cascade;
        drop table if exists medications cascade;
        drop table if exists patient_caregivers cascade;
        drop table if exists patients cascade;
        drop table if exists tenant_memberships cascade;
        drop table if exists profiles cascade;
        drop table if exists tenants cascade;
        drop type if exists incident_status cascade;
        drop type if exists dose_status cascade;
        drop type if exists membership_role cascade;
        drop type if exists tenant_type cascade;
        drop function if exists set_updated_at cascade;
        """
    )
