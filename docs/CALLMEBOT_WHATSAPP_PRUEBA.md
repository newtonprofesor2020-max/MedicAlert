# MedicAlert - Prueba WhatsApp con CallMeBot

## Variables necesarias

Configura estas variables en el contenedor que ejecuta Celery Worker:

```env
CALLMEBOT_ENABLED=true
CALLMEBOT_PHONE=+51999999999
CALLMEBOT_APIKEY=123456
CALLMEBOT_BASE_URL=https://api.callmebot.com/whatsapp.php
```

## Dónde se envía el WhatsApp

Para esta versión de prueba, el mensaje se envía al número configurado en:

```env
CALLMEBOT_PHONE
```

## Flujo de prueba

1. Activar CallMeBot con el número del familiar.
2. Crear una dosis 3 minutos adelante.
3. No presionar "Ya la tomé".
4. Esperar que pase la tolerancia.
5. Celery marcará la dosis como perdida.
6. Se abrirá una incidencia.
7. `process_notification_outbox` enviará WhatsApp por CallMeBot.

## Logs esperados

Cuando funcione, el worker debe mostrar algo parecido a:

```text
process_notification_outbox ... succeeded ... {'processed': 1}
```

En la tabla `notification_deliveries`, el canal debe quedar como:

```text
channel = whatsapp
provider = callmebot
status = sent
```

## Nota

Esta integración es solo para pruebas. Para uso con público real se recomienda reemplazar el proveedor por WhatsApp Cloud API de Meta.
