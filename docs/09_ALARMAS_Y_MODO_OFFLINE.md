# 09 — Alarmas y modo offline

## Objetivo

La alarma debe dispararse localmente aunque:

- no exista Internet;
- el backend esté temporalmente caído;
- FCM no llegue.

## Programación

El móvil sincroniza una ventana futura configurable, por ejemplo 14 días, y agenda alarmas locales.

Debe:

- reagendar tras reinicio cuando la plataforma lo permita;
- reconciliar cambios de timezone;
- cancelar horarios desactivados;
- evitar duplicados;
- conservar IDs estables;
- manejar cambios de reloj;
- informar si faltan permisos críticos.

## Restricciones de plataforma

El proyecto debe implementar el máximo comportamiento permitido por Android/iOS y documentar diferencias. No afirmar bloqueo total del dispositivo.

### Android

- canal de alarma de alta importancia;
- pantalla completa solo cuando sea permitido y apropiado;
- permisos de notificaciones;
- manejo de optimización de batería;
- receptor de reinicio;
- servicio/alarma exacta según las capacidades disponibles.

### iOS

- notificaciones locales;
- categorías y acciones;
- sonidos permitidos;
- límites del sistema;
- instrucciones al usuario cuando la configuración reduzca confiabilidad.

## Confirmación offline

La confirmación se guarda como operación local:

- ID local;
- occurrence_id;
- idempotency_key;
- client timestamp;
- device_id;
- payload;
- estado pending/sent/failed.

Al recuperar conexión:

1. enviar en orden;
2. aceptar respuesta idempotente;
3. resolver conflicto;
4. marcar sincronizada;
5. conservar auditoría local mínima.

## Conflictos

Casos:

- dos dispositivos confirman la misma dosis;
- un cuidador confirma antes que el paciente;
- el horario fue cancelado;
- el servidor ya marcó omitida;
- la hora del cliente es inválida.

Regla: el servidor decide estado canónico; no descarta la evidencia, la registra como intento o confirmación adicional según política.

## Posponer

- límite máximo;
- cantidad máxima;
- no mover silenciosamente el horario clínico;
- el evento original sigue siendo trazable;
- el escalamiento considera la política configurada.

## Modo de alta asistencia

Puede mantener recordatorios persistentes, voz y repetición. Debe permitir salida segura, respetar el sistema operativo y evitar patrones coercitivos.

## Pruebas

- sin Internet;
- reinicio;
- cambio timezone;
- horario de verano;
- teléfono apagado;
- permisos denegados;
- alarma duplicada;
- actualización del horario;
- cola de sincronización extensa.
