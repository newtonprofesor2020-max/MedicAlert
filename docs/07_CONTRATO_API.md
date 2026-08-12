# 07 — Contrato API

## Convenciones

Base: `/api/v1`

Headers:

- `Authorization: Bearer <jwt>`
- `X-Tenant-ID: <uuid>` cuando la ruta sea multi-tenant;
- `Idempotency-Key` en escrituras críticas;
- `X-Request-ID` opcional.

Paginación:

```json
{
  "items": [],
  "page": 1,
  "page_size": 20,
  "total": 0
}
```

## Auth y sesión

La autenticación primaria ocurre con Supabase Auth. El backend expone:

- `GET /auth/me`
- `POST /auth/logout-all`
- `GET /auth/sessions`
- `DELETE /auth/sessions/{device_id}`

Registro, login y recuperación pueden ejecutarse mediante SDK de Supabase desde Flutter, pero el resultado debe validarse contra `/auth/me`. No duplicar contraseñas en la base de negocio.

## Organizaciones

- `GET /tenants`
- `POST /tenants`
- `GET /tenants/{tenant_id}`
- `PATCH /tenants/{tenant_id}`
- `GET /tenants/{tenant_id}/members`
- `POST /tenants/{tenant_id}/invitations`
- `POST /invitations/{token}/accept`
- `PATCH /tenants/{tenant_id}/members/{membership_id}`
- `DELETE /tenants/{tenant_id}/members/{membership_id}`

## Pacientes

- `GET /patients`
- `POST /patients`
- `GET /patients/{patient_id}`
- `PATCH /patients/{patient_id}`
- `DELETE /patients/{patient_id}`
- `GET /patients/{patient_id}/caregivers`
- `POST /patients/{patient_id}/caregivers`
- `PATCH /patients/{patient_id}/caregivers/{relationship_id}`
- `DELETE /patients/{patient_id}/caregivers/{relationship_id}`

## Medicamentos

- `GET /patients/{patient_id}/medications`
- `POST /patients/{patient_id}/medications`
- `GET /medications/{medication_id}`
- `PATCH /medications/{medication_id}`
- `DELETE /medications/{medication_id}`
- `POST /medications/{medication_id}/photo-upload-url`

## Horarios

- `GET /medications/{medication_id}/schedules`
- `POST /medications/{medication_id}/schedules`
- `GET /schedules/{schedule_id}`
- `PATCH /schedules/{schedule_id}`
- `DELETE /schedules/{schedule_id}`
- `POST /schedules/{schedule_id}/preview`

## Ocurrencias y sincronización

- `GET /patients/{patient_id}/dose-occurrences`
- `GET /dose-occurrences/{occurrence_id}`
- `POST /dose-occurrences/{occurrence_id}/confirm`
- `POST /dose-occurrences/{occurrence_id}/skip`
- `POST /sync/pull`
- `POST /sync/push`

Confirmación:

```json
{
  "confirmed_at_client": "2026-06-28T12:03:00Z",
  "device_id": "uuid",
  "method": "manual",
  "battery_percent": 73,
  "location": null,
  "note": null
}
```

## Políticas e incidentes

- `GET /patients/{patient_id}/escalation-policy`
- `PUT /patients/{patient_id}/escalation-policy`
- `GET /incidents`
- `GET /incidents/{incident_id}`
- `POST /incidents/{incident_id}/acknowledge`
- `POST /incidents/{incident_id}/resolve`
- `GET /incidents/{incident_id}/deliveries`

## Notificaciones

- `GET /notifications`
- `PATCH /notifications/{notification_id}/read`
- `POST /devices`
- `DELETE /devices/{device_id}`
- `POST /notifications/test` solo administrador/configuración y con límites.

## Dashboard y reportes

- `GET /dashboard/today`
- `GET /dashboard/compliance`
- `POST /reports`
- `GET /reports/{report_id}`
- `GET /reports/{report_id}/download`

## Configuración

- `GET /settings`
- `PATCH /settings`
- `GET /plans`
- `GET /subscription`
- `POST /subscription/checkout-session`
- `POST /webhooks/payments/{provider}`

## Administración

- `GET /admin/tenants`
- `GET /admin/users`
- `GET /admin/jobs`
- `GET /admin/integrations/health`
- `GET /admin/audit-logs`
- `GET /admin/metrics`

## Códigos HTTP

- 200 lectura/actualización;
- 201 creación;
- 202 proceso asíncrono;
- 204 eliminación;
- 400 solicitud inválida;
- 401 no autenticado;
- 403 no autorizado;
- 404 no encontrado dentro del alcance;
- 409 conflicto/idempotencia;
- 422 validación;
- 429 límite;
- 503 dependencia no disponible.

## Webhooks

- verificar firma;
- guardar evento recibido;
- idempotencia por ID del proveedor;
- responder rápido;
- procesar en background;
- nunca confiar en campos no verificados.
