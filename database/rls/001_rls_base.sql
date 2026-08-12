-- Base Supabase RLS. Ajustar las claims JWT si el proyecto usa nombres diferentes.
alter table tenants enable row level security;
alter table tenant_memberships enable row level security;
alter table patients enable row level security;
alter table medications enable row level security;
alter table medication_schedules enable row level security;
alter table dose_occurrences enable row level security;
alter table dose_confirmations enable row level security;
alter table incidents enable row level security;

drop policy if exists tenant_member_can_read_tenants on tenants;
create policy tenant_member_can_read_tenants on tenants
for select using (
  exists (
    select 1 from tenant_memberships tm
    where tm.tenant_id = tenants.id and tm.user_id = auth.uid() and tm.status = 'active'
  )
);

drop policy if exists tenant_member_can_read_patients on patients;
create policy tenant_member_can_read_patients on patients
for select using (
  exists (
    select 1 from tenant_memberships tm
    where tm.tenant_id = patients.tenant_id and tm.user_id = auth.uid() and tm.status = 'active'
  )
);
