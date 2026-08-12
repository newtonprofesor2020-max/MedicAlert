# 10 — Notificaciones e integraciones

## Canales

- push FCM;
- WhatsApp;
- correo;
- notificación in-app.

## Arquitectura de proveedores

Interfaces:

- `PushProvider`;
- `WhatsAppProvider`;
- `EmailProvider`;
- `PaymentProvider`.

Implementaciones reales y una implementación local de desarrollo claramente identificada.

## Outbox

Toda solicitud de notificación nace dentro de la misma transacción que el evento de dominio.

Estados:

- pending;
- processing;
- sent;
- delivered cuando el proveedor lo informe;
- failed_retryable;
- failed_terminal.

## Firebase

- registrar tokens por dispositivo;
- invalidar tokens rechazados;
- payload mínimo;
- no incluir datos médicos sensibles innecesarios;
- deep links;
- configuración por plataforma;
- prueba de envío real documentada.

## WhatsApp

- plantillas aprobadas;
- variables;
- locale;
- opt-in;
- ventana y reglas del proveedor;
- webhook de estados;
- firma;
- idempotencia;
- reintentos;
- logs sanitizados.

Ejemplos de eventos:

- dosis no confirmada;
- incidente escalado;
- incidente atendido;
- resumen diario opcional.

## Correo

- plantillas HTML/texto;
- proveedor configurable;
- enlace seguro;
- no adjuntar información sensible por defecto;
- manejo de rebotes si el proveedor lo soporta.

## Estrategia de escalamiento

Ejemplo:

- T+5: nueva alarma local;
- T+10: push al cuidador prioritario;
- T+20: WhatsApp al cuidador prioritario;
- T+30: push/WhatsApp al segundo cuidador;
- T+45: correo o canal adicional.

Los tiempos son configurables. No contactar servicios públicos de emergencia automáticamente en el MVP.

## Reintentos

- backoff exponencial con jitter;
- límite por canal;
- dead-letter o estado terminal;
- no duplicar mensajes;
- usar clave de deduplicación.

## Plantillas

Versionadas por:

- código;
- idioma;
- canal;
- versión;
- estado.

## Salud de integración

Panel administrador:

- configurada/no configurada;
- última prueba;
- última falla;
- cola pendiente;
- tasa de éxito;
- latencia aproximada.

No mostrar secretos.
