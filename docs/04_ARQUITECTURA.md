# 04 — Arquitectura

## Estilo

Monolito modular con trabajadores asíncronos. Esta decisión reduce complejidad operativa del MVP sin impedir separar servicios posteriormente.

## Componentes

### Cliente Flutter

- aplicación móvil paciente/familiar;
- panel web responsivo;
- almacenamiento local;
- programación de alarmas;
- cola de sincronización;
- consumo exclusivo de API de negocio.

### FastAPI

Módulos:

- auth;
- organizations;
- users;
- patients;
- caregivers;
- medications;
- schedules;
- dose_occurrences;
- confirmations;
- incidents;
- notifications;
- reports;
- subscriptions;
- admin;
- audit.

### PostgreSQL/Supabase

Fuente de verdad para datos persistentes.

### Supabase Auth

Emite tokens. FastAPI valida firma, audiencia, expiración y usuario.

### Supabase Storage

Fotografías mediante rutas privadas y URLs firmadas.

### Redis

- rate limit;
- locks distribuidos;
- idempotencia temporal;
- cache de lectura;
- broker/resultados Celery según configuración;
- deduplicación de jobs.

### Celery Worker

- generación de ocurrencias;
- escalamiento;
- notificaciones;
- reintentos;
- reportes;
- conciliación.

### Celery Beat

Programa jobs periódicos, no cada alarma individual de forma ingenua. Debe buscar ventanas de trabajo y aplicar locks.

## Flujo de dosis

1. Se crea o modifica un horario.
2. El backend genera ocurrencias futuras dentro de una ventana configurable.
3. El móvil sincroniza las ocurrencias del paciente.
4. El móvil programa alarmas locales.
5. A la hora prevista, la alarma se muestra sin depender de Internet.
6. El paciente confirma.
7. El cliente guarda localmente y envía a API con clave de idempotencia.
8. El backend actualiza la ocurrencia.
9. Si no hay confirmación, el worker crea o continúa un incidente.
10. Los cuidadores reciben notificaciones según política.
11. Dashboard y reportes reflejan el estado.

## Principio de doble mecanismo

- **Alarma primaria:** local en dispositivo.
- **Supervisión secundaria:** servidor, para detectar falta de confirmación.

El servidor no debe depender de que una notificación push sea recibida para considerar que existía una dosis programada.

## Tiempo

- almacenar instantes en UTC;
- conservar zona horaria IANA del paciente;
- calcular recurrencias en hora local;
- manejar horario de verano;
- no almacenar solo “08:00” sin timezone y vigencia;
- registrar `scheduled_at_utc` y `scheduled_local_date`.

## Consistencia

- transacciones para confirmación e incidente;
- constraints únicos;
- claves de idempotencia;
- lock por paciente/ventana al generar ocurrencias;
- outbox transaccional para eventos de notificación;
- reintentos con backoff;
- estados terminales inmutables salvo corrección auditada.

## Fronteras

El cliente no debe escribir directamente en tablas de negocio. Puede usar Supabase Auth para autenticación, pero toda operación de dominio pasa por FastAPI.

## Diagrama textual

```text
Flutter Mobile/Web
       |
       | HTTPS + JWT
       v
FastAPI ---------------- Supabase Storage
  |  \
  |   \---- Redis
  |
PostgreSQL/Supabase
  |
Transactional Outbox
  |
Celery Worker/Beat
  |---- FCM
  |---- WhatsApp
  |---- Email
```
