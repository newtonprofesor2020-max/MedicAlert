# Implementation Status — MedGuardian 0.1.0

## Entregado

- API FastAPI versionada `/api/v1`.
- Health checks `/health/live` y `/health/ready`.
- Docker Compose con PostgreSQL, Redis, backend, Celery worker, Celery Beat y frontend web.
- Migración Alembic inicial basada en el modelo de datos de referencia.
- Seed local idempotente con tenant, usuario, paciente, medicamento, horario y ocurrencias.
- CRUD base de tenants, miembros, invitaciones, pacientes, cuidadores, medicamentos, horarios, ocurrencias, incidentes, notificaciones, reportes, configuración y administración.
- Confirmación idempotente de dosis con `Idempotency-Key`.
- Worker para marcar dosis omitidas, abrir incidentes y procesar outbox.
- Frontend Flutter base con navegación y consumo de API real.
- Auditoría de acciones sensibles.
- Rate limiting usando Redis.
- Adaptadores de integración con fallo explícito cuando no hay credenciales.

## Limitaciones conocidas

- Para producción, Supabase Auth debe configurarse con verificación criptográfica JWKS según proyecto real; el modo local usa `dev-owner`.
- Storage privado requiere credenciales reales de Supabase.
- FCM, WhatsApp, SMTP y pagos no se activan sin credenciales válidas.
- La app móvil compila en ambientes con Flutter; iOS requiere macOS y Xcode.
- Las políticas RLS incluidas son una base y deben validarse con las claims finales de Supabase.
