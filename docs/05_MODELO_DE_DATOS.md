# 05 — Modelo de datos

## Convenciones

- UUID como PK;
- `created_at`, `updated_at`;
- borrado lógico solo donde sea necesario;
- `tenant_id` obligatorio en tablas de negocio;
- enums PostgreSQL o checks documentados;
- timestamps `timestamptz`;
- importes en unidad menor;
- JSONB solo para metadatos variables, no para evadir modelado.

## Entidades

### tenants

Organización familiar o empresarial.

Campos clave:

- id;
- type: family, organization;
- name;
- slug;
- status;
- plan_code;
- timezone_default.

### profiles

Extensión del usuario de Supabase Auth.

- id = auth user id;
- full_name;
- phone;
- locale;
- avatar_path;
- status.

### tenant_memberships

- tenant_id;
- user_id;
- role;
- status;
- invited_by;
- joined_at.

Constraint único `(tenant_id, user_id)`.

### patients

- tenant_id;
- first_name;
- last_name;
- birth_date opcional;
- timezone;
- locale;
- avatar_path;
- phone opcional;
- accessibility_settings JSONB validado;
- status.

### patient_caregivers

Relaciona paciente y miembro.

- patient_id;
- membership_id;
- priority;
- receives_alerts;
- can_edit_medications;
- can_confirm_on_behalf;
- active.

### medications

- patient_id;
- name;
- strength;
- pharmaceutical_form;
- instructions;
- photo_path;
- color;
- shape;
- inventory_count opcional;
- inventory_unit;
- start_date;
- end_date;
- active.

### medication_schedules

- medication_id;
- timezone;
- recurrence_type;
- recurrence_rule;
- local_time;
- days_of_week;
- interval_days;
- valid_from;
- valid_until;
- grace_minutes;
- active;
- version.

No sobrescribir historial; cambios significativos crean nueva versión/vigencia.

### dose_occurrences

- schedule_id;
- patient_id;
- medication_id;
- scheduled_at_utc;
- scheduled_local_date;
- status;
- confirmed_at;
- delay_seconds;
- source;
- version.

Constraint único `(schedule_id, scheduled_at_utc)`.

### dose_confirmations

Registro append-only.

- occurrence_id;
- patient_id;
- confirmed_by_user_id opcional;
- device_id;
- confirmation_method;
- confirmed_at_client;
- received_at_server;
- location opcional;
- battery_percent opcional;
- note;
- idempotency_key.

### escalation_policies

- patient_id;
- name;
- active;
- start_after_minutes;
- close_on_confirmation.

### escalation_steps

- policy_id;
- step_order;
- delay_from_previous_minutes;
- channel;
- recipient_membership_id;
- template_code;
- max_attempts.

### incidents

- occurrence_id;
- policy_id;
- status;
- opened_at;
- acknowledged_at;
- acknowledged_by;
- closed_at;
- close_reason;
- current_step.

Constraint: un incidente activo por ocurrencia.

### notification_outbox

- tenant_id;
- event_type;
- aggregate_type;
- aggregate_id;
- payload;
- status;
- available_at;
- attempts;
- last_error.

### notification_deliveries

- outbox_id;
- channel;
- recipient;
- provider;
- provider_message_id;
- status;
- attempted_at;
- delivered_at;
- error_code;
- error_detail_sanitized.

### device_tokens

- user_id;
- patient_id opcional;
- platform;
- token cifrado o protegido;
- device_id;
- last_seen_at;
- active.

### audit_logs

- tenant_id;
- actor_user_id;
- action;
- entity_type;
- entity_id;
- before_data filtrado;
- after_data filtrado;
- ip_hash;
- user_agent;
- created_at.

### subscriptions

- tenant_id;
- provider;
- external_customer_id;
- external_subscription_id;
- plan_code;
- status;
- current_period_end.

### idempotency_records

- scope;
- key;
- request_hash;
- response_status;
- response_body;
- expires_at.

## Índices mínimos

- todas las FK;
- `(tenant_id, status)`;
- `dose_occurrences(patient_id, scheduled_at_utc)`;
- `dose_occurrences(status, scheduled_at_utc)`;
- `incidents(status, opened_at)`;
- `notification_outbox(status, available_at)`;
- `audit_logs(tenant_id, created_at desc)`;
- índices parciales para registros activos.

## RLS

Las policies deben derivar acceso de `auth.uid()` y memberships activas.

Principios:

- un usuario solo ve tenants donde es miembro;
- un cuidador solo ve pacientes asignados;
- un paciente solo ve su propio perfil y dosis;
- el administrador de plataforma usa un canal de servicio separado;
- nunca exponer `service_role` al cliente;
- Storage privado con policies por tenant y rutas predecibles seguras.

## Migraciones

Usar Alembic como fuente de migración del backend. El SQL de Supabase/RLS debe versionarse y aplicarse de forma reproducible.
