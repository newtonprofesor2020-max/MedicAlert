# MedicAlert V14 - Escalamiento WhatsApp UltraMsg

Este parche agrega reenvío/escalamiento de WhatsApp para incidentes abiertos.

## Funcionamiento

1. Cuando una dosis vence y pasa la tolerancia, MedicAlert abre una incidencia y envía el primer WhatsApp a los parientes activos.
2. Si la incidencia sigue abierta, Celery envía recordatorios posteriores según `ULTRAMSG_ESCALATION_MINUTES`.
3. Cuando el paciente confirma la dosis, el backend cierra la incidencia y los recordatorios se detienen.

## Variables recomendadas en `celery-worker`

```env
ULTRAMSG_ENABLED=true
ULTRAMSG_INSTANCE_ID=instanceXXXX
ULTRAMSG_TOKEN=TU_TOKEN_REAL
ULTRAMSG_TO=51997051720
ULTRAMSG_ESCALATION_ENABLED=true
ULTRAMSG_ESCALATION_MINUTES=1,5,10
```

Para producción usa una cadencia menos agresiva, por ejemplo:

```env
ULTRAMSG_ESCALATION_MINUTES=5,15,30
```

## Logs esperados

Después del primer envío:

```text
{'marked_missed': 1, 'incidents_opened': 1, 'whatsapp_sent': 2, 'whatsapp_failed': 0, 'whatsapp_recipients': 2}
```

En los recordatorios:

```text
{'processed': 0, 'whatsapp_sent': 0, 'whatsapp_failed': 0, 'escalation_processed': 1, 'escalation_sent': 2, 'escalation_failed': 0, 'escalation_recipients': 2}
```

## Nota

El sonido/vibración depende del celular y de las notificaciones de WhatsApp del pariente.
