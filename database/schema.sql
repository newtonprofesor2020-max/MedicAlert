create extension if not exists pgcrypto;

DO $$ BEGIN
  CREATE TYPE tenant_type AS ENUM ('family', 'organization');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE TYPE membership_role AS ENUM ('owner', 'admin', 'caregiver', 'family_member', 'patient', 'viewer');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE TYPE dose_status AS ENUM ('scheduled', 'confirmed', 'overdue', 'missed', 'skipped', 'cancelled');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN
  CREATE TYPE incident_status AS ENUM ('open', 'acknowledged', 'resolved', 'exhausted');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

create or replace function set_updated_at() returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

create table if not exists tenants (
  id uuid primary key default gen_random_uuid(),
  type tenant_type not null default 'family',
  name text not null,
  slug text not null unique,
  status text not null default 'active',
  plan_code text not null default 'free',
  timezone_default text not null default 'UTC',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists profiles (
  id uuid primary key,
  full_name text not null,
  phone text,
  locale text not null default 'es',
  avatar_path text,
  status text not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists tenant_memberships (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  user_id uuid not null references profiles(id) on delete cascade,
  role membership_role not null,
  status text not null default 'active',
  invited_by uuid references profiles(id),
  joined_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tenant_id, user_id)
);

create table if not exists patients (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  user_id uuid references profiles(id),
  first_name text not null,
  last_name text not null,
  birth_date date,
  timezone text not null,
  locale text not null default 'es',
  avatar_path text,
  phone text,
  accessibility_settings jsonb not null default '{}'::jsonb,
  status text not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists patient_caregivers (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  patient_id uuid not null references patients(id) on delete cascade,
  membership_id uuid not null references tenant_memberships(id) on delete cascade,
  priority integer not null default 1 check (priority > 0),
  receives_alerts boolean not null default true,
  can_edit_medications boolean not null default false,
  can_confirm_on_behalf boolean not null default false,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (patient_id, membership_id)
);

create table if not exists medications (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  patient_id uuid not null references patients(id) on delete cascade,
  name text not null,
  strength text,
  pharmaceutical_form text,
  instructions text,
  photo_path text,
  color text,
  shape text,
  inventory_count numeric,
  inventory_unit text,
  start_date date not null,
  end_date date,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (end_date is null or end_date >= start_date)
);

create table if not exists medication_schedules (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  medication_id uuid not null references medications(id) on delete cascade,
  timezone text not null,
  recurrence_type text not null,
  recurrence_rule jsonb not null default '{}'::jsonb,
  local_time time not null,
  valid_from date not null,
  valid_until date,
  grace_minutes integer not null default 0 check (grace_minutes >= 0),
  version integer not null default 1,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (valid_until is null or valid_until >= valid_from)
);

create table if not exists dose_occurrences (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  schedule_id uuid not null references medication_schedules(id) on delete restrict,
  patient_id uuid not null references patients(id) on delete cascade,
  medication_id uuid not null references medications(id) on delete restrict,
  scheduled_at_utc timestamptz not null,
  scheduled_local_date date not null,
  status dose_status not null default 'scheduled',
  confirmed_at timestamptz,
  delay_seconds integer,
  source text not null default 'scheduler',
  version integer not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (schedule_id, scheduled_at_utc)
);

create table if not exists dose_confirmations (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  occurrence_id uuid not null references dose_occurrences(id) on delete cascade,
  patient_id uuid not null references patients(id) on delete cascade,
  confirmed_by_user_id uuid references profiles(id),
  device_id uuid,
  confirmation_method text not null,
  confirmed_at_client timestamptz not null,
  received_at_server timestamptz not null default now(),
  latitude numeric,
  longitude numeric,
  battery_percent integer check (battery_percent between 0 and 100),
  note text,
  idempotency_key text not null,
  created_at timestamptz not null default now(),
  unique (tenant_id, idempotency_key)
);

create table if not exists escalation_policies (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  patient_id uuid not null references patients(id) on delete cascade,
  name text not null,
  start_after_minutes integer not null default 10 check (start_after_minutes >= 0),
  close_on_confirmation boolean not null default true,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists escalation_steps (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  policy_id uuid not null references escalation_policies(id) on delete cascade,
  step_order integer not null check (step_order > 0),
  delay_from_previous_minutes integer not null check (delay_from_previous_minutes >= 0),
  channel text not null,
  recipient_membership_id uuid not null references tenant_memberships(id),
  template_code text not null,
  max_attempts integer not null default 3 check (max_attempts > 0),
  unique (policy_id, step_order)
);

create table if not exists incidents (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  occurrence_id uuid not null references dose_occurrences(id) on delete cascade,
  policy_id uuid references escalation_policies(id),
  status incident_status not null default 'open',
  opened_at timestamptz not null default now(),
  acknowledged_at timestamptz,
  acknowledged_by uuid references profiles(id),
  closed_at timestamptz,
  close_reason text,
  current_step integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists ux_active_incident_per_occurrence on incidents (occurrence_id) where status in ('open', 'acknowledged');

create table if not exists notification_outbox (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  event_type text not null,
  aggregate_type text not null,
  aggregate_id uuid not null,
  payload jsonb not null,
  status text not null default 'pending',
  available_at timestamptz not null default now(),
  attempts integer not null default 0,
  last_error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists notification_deliveries (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  outbox_id uuid not null references notification_outbox(id) on delete cascade,
  channel text not null,
  recipient text not null,
  provider text not null,
  provider_message_id text,
  status text not null,
  attempted_at timestamptz not null default now(),
  delivered_at timestamptz,
  error_code text,
  error_detail_sanitized text
);

create table if not exists notifications (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  user_id uuid not null references profiles(id) on delete cascade,
  title text not null,
  body text not null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists devices (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  user_id uuid not null references profiles(id) on delete cascade,
  platform text not null,
  push_token text,
  device_name text,
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table if not exists reports (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  requested_by uuid not null references profiles(id),
  report_type text not null,
  parameters jsonb not null default '{}'::jsonb,
  status text not null default 'completed',
  file_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists app_settings (
  tenant_id uuid primary key references tenants(id) on delete cascade,
  settings jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table if not exists invitations (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references tenants(id) on delete cascade,
  email text not null,
  role membership_role not null,
  token text not null unique,
  status text not null default 'pending',
  created_by uuid not null references profiles(id),
  accepted_by uuid references profiles(id),
  created_at timestamptz not null default now(),
  accepted_at timestamptz
);

create table if not exists webhook_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  provider_event_id text not null,
  payload jsonb not null,
  processed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (provider, provider_event_id)
);

create table if not exists audit_logs (
  id bigint generated always as identity primary key,
  tenant_id uuid references tenants(id) on delete set null,
  actor_user_id uuid references profiles(id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  before_data jsonb,
  after_data jsonb,
  ip_hash text,
  user_agent text,
  created_at timestamptz not null default now()
);

create index if not exists ix_occurrences_patient_time on dose_occurrences(patient_id, scheduled_at_utc);
create index if not exists ix_occurrences_status_time on dose_occurrences(status, scheduled_at_utc);
create index if not exists ix_outbox_status_available on notification_outbox(status, available_at);
create index if not exists ix_incidents_status_opened on incidents(status, opened_at);
create index if not exists ix_audit_tenant_created on audit_logs(tenant_id, created_at desc);
create index if not exists ix_memberships_user on tenant_memberships(user_id, status);
create index if not exists ix_patients_tenant_status on patients(tenant_id, status);
create index if not exists ix_medications_patient_active on medications(patient_id, active);

DO $$ DECLARE r record; BEGIN
  FOR r IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' AND tablename IN (
    'tenants','profiles','tenant_memberships','patients','medications','medication_schedules',
    'dose_occurrences','escalation_policies','incidents','notification_outbox','reports'
  ) LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_%I_updated_at ON %I', r.tablename, r.tablename);
    EXECUTE format('CREATE TRIGGER trg_%I_updated_at BEFORE UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION set_updated_at()', r.tablename, r.tablename);
  END LOOP;
END $$;
