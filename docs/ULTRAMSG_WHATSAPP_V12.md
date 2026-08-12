# MedicAlert UltraMsg WhatsApp V12

Esta versión envía WhatsApp inmediatamente cuando Celery marca una dosis como perdida y abre una incidencia.

Variables requeridas en `celery-worker`:

```env
ULTRAMSG_ENABLED=true
ULTRAMSG_INSTANCE_ID=instanceXXXX
ULTRAMSG_TOKEN=TU_TOKEN_REAL
ULTRAMSG_TO=51997051720
```

El log esperado en `mark_missed_and_open_incidents` ahora incluye:

```text
{'marked_missed': 1, 'incidents_opened': 1, 'whatsapp_sent': 1, 'whatsapp_failed': 0}
```

Si aparece `whatsapp_failed: 1`, revise la tabla `notification_deliveries` o las credenciales de UltraMsg.
