# 19 — Plan de implementación

## Fase 0 — Bootstrap

- monorepo;
- Docker;
- configuración;
- CI;
- health;
- lint;
- tests base.

Salida: entorno levanta.

## Fase 1 — Identidad y tenancy

- Supabase Auth;
- perfiles;
- tenants;
- memberships;
- roles;
- RLS;
- Flutter login/registro.

Salida: usuario entra y cambia de tenant.

## Fase 2 — Pacientes y cuidadores

- CRUD;
- permisos;
- Storage;
- pantallas;
- auditoría.

Salida: familiar crea paciente y asigna cuidador.

## Fase 3 — Medicamentos y horarios

- CRUD;
- recurrencia;
- preview;
- versionado;
- ocurrencias.

Salida: se genera calendario correcto.

## Fase 4 — Móvil offline y alarmas

- DB local;
- sync;
- alarmas;
- confirmación;
- reconciliación.

Salida: confirmación offline verificable.

## Fase 5 — Incidentes y notificaciones

- políticas;
- outbox;
- Celery;
- FCM;
- WhatsApp;
- correo;
- panel de incidentes.

Salida: omisión escala sin duplicados.

## Fase 6 — Dashboard y reportes

- agregaciones;
- exportación;
- gráficos;
- filtros.

Salida: familiar entiende cumplimiento.

## Fase 7 — Planes y administración

- límites;
- suscripción preparada;
- admin;
- salud de integraciones.

Salida: SaaS operable.

## Fase 8 — Hardening

- seguridad;
- carga;
- observabilidad;
- E2E;
- documentación;
- despliegue staging.

Salida: release candidate.

## Fase 9 — Aceptación

- ejecutar checklist;
- corregir;
- generar evidencias;
- tag;
- changelog;
- entrega.

## Puertas de calidad

No avanzar si:

- CI rojo;
- migración falla;
- aislamiento tenant falla;
- frontend no compila;
- flujo crítico sin prueba;
- documentación contradice código.
