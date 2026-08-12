# Matriz de trazabilidad

| Documento | Requisito | Implementación |
|---|---|---|
| PRD E01 | Auth y sesión | `/api/v1/auth/me`, sesiones por dispositivo, modo Supabase-ready |
| PRD E02 | Organización y membresías | `/tenants`, miembros, invitaciones y aislamiento por `X-Tenant-ID` |
| PRD E03 | Pacientes | CRUD `/patients` y cuidadores |
| PRD E04 | Medicamentos | CRUD `/patients/{id}/medications` y endpoint de foto |
| PRD E05 | Programación | CRUD horarios y generación de ocurrencias futuras |
| PRD E06 | Alarmas | Flutter incluye pantalla de próxima dosis y cola offline |
| PRD E07 | Confirmación | `/dose-occurrences/{id}/confirm` con idempotencia |
| PRD E08 | Escalamiento | Políticas, incidentes, worker de omisiones y outbox |
| PRD E09 | Panel familiar | Flutter Web con dashboard, pacientes, medicamentos e incidentes |
| PRD E10 | Reportes | Métricas y descarga CSV |
| PRD E11 | Administración | Métricas, tenants, usuarios, jobs, integraciones y auditoría |
| DevOps | Docker Compose | `docker compose up --build` |
| Seguridad | Auditoría y rate limit | `audit_logs`, middleware Redis, headers tenant |
