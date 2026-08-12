# MedicAlert V13 - Parientes por WhatsApp UltraMsg

Este parche agrega la opción **Parientes** para registrar familiares que recibirán mensajes de WhatsApp cuando una dosis quede como no confirmada.

## Uso

1. Entra a **Pacientes**.
2. En la tarjeta del paciente, presiona **Parientes**.
3. Agrega nombre, parentesco, WhatsApp y prioridad.
4. Activa **Recibe alertas por WhatsApp**.
5. Crea una dosis de prueba y no la confirmes.
6. Cuando pase la tolerancia, Celery enviará WhatsApp a los parientes activos.

## Variables UltraMsg

En `celery-worker` mantén:

```env
ULTRAMSG_ENABLED=true
ULTRAMSG_INSTANCE_ID=instanceXXXX
ULTRAMSG_TOKEN=TU_TOKEN_REAL
```

`ULTRAMSG_TO` queda como respaldo si no hay parientes registrados.

## Sonido o vibración

El sonido/vibración depende del celular del familiar. MedicAlert envía el WhatsApp, pero WhatsApp/Android/iOS controlan cómo se notifica. Revisa que el chat no esté silenciado y que WhatsApp tenga permisos de notificación.
