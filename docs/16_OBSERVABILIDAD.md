# 16 — Observabilidad

## Logs estructurados

Campos:

- timestamp;
- level;
- service;
- environment;
- request_id;
- trace_id;
- tenant_id pseudonimizado;
- user_id pseudonimizado;
- event;
- duration_ms;
- status;
- error_code.

## Métricas

### API

- requests;
- latencia;
- errores;
- 429;
- conexiones DB;
- cache hit.

### Dosis

- ocurrencias generadas;
- confirmadas;
- omitidas;
- retraso;
- duplicados evitados.

### Jobs

- pendientes;
- ejecutados;
- fallidos;
- reintentos;
- duración;
- lag.

### Notificaciones

- enviadas;
- entregadas;
- fallidas;
- latencia;
- por canal.

## Alertas

- API no disponible;
- DB/Redis no disponible;
- cola acumulada;
- beat sin latido;
- tasa de fallo de notificación;
- errores de migración;
- confirmaciones sin procesar;
- almacenamiento lleno.

## Trazabilidad

Propagar `request_id` desde API a outbox, job y delivery.

## Sentry/APM

Preparar integración configurable. Filtrar datos sensibles antes de enviar eventos.

## Dashboard operativo

- salud general;
- errores recientes;
- trabajos fallidos;
- integraciones;
- cola;
- tasa de confirmación;
- latencia.

## Runbooks

- Redis caído;
- DB saturada;
- WhatsApp caído;
- FCM rechazando tokens;
- worker detenido;
- migración fallida;
- incremento de omisiones;
- incidente de seguridad.
