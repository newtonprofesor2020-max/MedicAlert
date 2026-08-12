# 06 — Backend FastAPI

## Estructura por capas

- `api`: routers, dependencias, serialización;
- `application`: casos de uso;
- `domain`: entidades, reglas, interfaces;
- `infrastructure`: SQLAlchemy, Redis, proveedores;
- `workers`: tareas Celery;
- `core`: configuración, seguridad, logs;
- `tests`.

## Requisitos

- Python tipado;
- Pydantic;
- SQLAlchemy async;
- Alembic;
- FastAPI;
- validación JWT de Supabase;
- Swagger;
- OpenAPI exportable;
- health/readiness;
- error envelope uniforme;
- request ID;
- idempotencia;
- paginación cursor o page/size consistente;
- filtros y ordenamiento allowlist;
- rate limiter Redis;
- CORS por configuración;
- métricas.

## Respuesta estándar de error

```json
{
  "error": {
    "code": "DOSE_ALREADY_CONFIRMED",
    "message": "La dosis ya fue confirmada.",
    "details": {},
    "request_id": "..."
  }
}
```

No devolver stack traces en producción.

## Autenticación

- recibir Bearer JWT;
- verificar firma con JWKS;
- verificar `exp`, `iss`, `aud` según configuración;
- resolver perfil y membresías;
- exigir tenant por ruta o header validado;
- no confiar en roles enviados por el cliente.

## Autorización

Dependencias:

- `require_authenticated_user`;
- `require_tenant_member`;
- `require_role`;
- `require_patient_access`;
- `require_platform_admin`.

## Casos de uso críticos

### Crear horario

- validar medicamento activo;
- validar vigencia;
- validar timezone;
- persistir versión;
- generar ocurrencias futuras;
- emitir evento de sincronización.

### Confirmar dosis

- validar acceso;
- validar idempotency key;
- bloquear ocurrencia;
- rechazar estado incompatible;
- insertar confirmación append-only;
- actualizar ocurrencia;
- calcular retraso;
- cerrar incidente si política lo indica;
- crear evento outbox;
- confirmar transacción;
- devolver estado canónico.

### Procesar escalamiento

- obtener incidentes vencidos;
- lock distribuido;
- verificar si ya se confirmó;
- ejecutar paso;
- registrar delivery;
- programar siguiente paso;
- marcar agotado si corresponde.

## Cache

Solo cachear lecturas reconstruibles:

- configuración de tenant;
- límites de plan;
- permisos resueltos por corto plazo;
- dashboard agregado con TTL corto.

Invalidar tras escritura. No usar cache como fuente de verdad.

## Jobs

- `generate_dose_occurrences`;
- `detect_overdue_doses`;
- `advance_incidents`;
- `dispatch_notification_outbox`;
- `retry_failed_deliveries`;
- `build_report`;
- `reconcile_device_tokens`;
- `cleanup_expired_idempotency`;
- `subscription_reconciliation`.

## Salud

### `/health/live`

Confirma que el proceso responde.

### `/health/ready`

Comprueba dependencias críticas con timeout:

- base de datos;
- Redis;
- estado de migraciones.

No debe bloquear por proveedores externos no críticos, pero debe reportarlos en un campo de dependencias.

## Documentación

Cada endpoint debe incluir:

- propósito;
- permisos;
- request;
- response;
- errores;
- idempotencia;
- ejemplos;
- códigos HTTP.

## Calidad

- Ruff;
- mypy o pyright;
- pytest;
- cobertura configurable, objetivo mínimo 80% backend;
- Bandit u otra comprobación;
- bloqueo de CI ante migraciones divergentes.
