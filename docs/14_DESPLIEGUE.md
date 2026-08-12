# 14 — Despliegue

## Topología sugerida

### Producción

- Supabase: Auth, PostgreSQL, Storage;
- Render u otro PaaS: FastAPI;
- servicio worker;
- servicio scheduler singleton;
- Redis administrado;
- Vercel u hosting estático para web si se usa build compatible;
- Firebase;
- WhatsApp Cloud API;
- proveedor de correo.

## Requisitos previos

- dominio;
- HTTPS;
- proyecto Supabase;
- proyecto Firebase;
- cuenta/proveedor WhatsApp;
- proveedor de correo;
- Redis;
- secretos;
- política de backup;
- monitoreo.

## Orden

1. crear base y Auth;
2. aplicar migraciones;
3. configurar Storage y RLS;
4. desplegar Redis;
5. desplegar backend;
6. desplegar worker;
7. desplegar beat;
8. configurar webhooks;
9. desplegar Flutter Web;
10. configurar móvil;
11. ejecutar smoke tests.

## Migraciones

- backup previo;
- lock de migración;
- migraciones expand/contract para cambios destructivos;
- no editar migraciones ya publicadas;
- rollback o procedimiento de recuperación.

## Scheduler

Debe existir una sola instancia activa de Beat o un mecanismo de líder. Las tareas deben ser idempotentes aun así.

## Variables

Todas documentadas en `.env.example`, con:

- descripción;
- requerida;
- ejemplo no secreto;
- entorno;
- formato.

## Smoke tests

- health;
- login;
- crear paciente;
- crear medicamento;
- crear horario;
- generar ocurrencia;
- confirmar;
- crear incidente de prueba;
- enviar notificación de prueba con credenciales;
- exportar reporte;
- verificar aislamiento de tenant.

## Backups

Documentar:

- frecuencia;
- retención;
- restauración;
- prueba periódica;
- RPO/RTO objetivo;
- responsable.

## Rollback

- conservar imagen anterior;
- cambios de base compatibles;
- desactivar workers nuevos;
- revertir frontend;
- verificar colas.
