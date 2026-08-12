# Prueba de WhatsApp con UltraMsg en MedicAlert

## 1. Crear cuenta y conectar WhatsApp

1. Crea una cuenta en UltraMsg.
2. Crea una instancia.
3. Escanea el QR con WhatsApp desde el celular que enviará los mensajes.
4. Copia el `Instance ID` y el `Token`.

## 2. Configurar Docker

Agrega estas variables en el servicio `celery-worker` de `docker-compose.yml` o en tu archivo `.env` cargado por ese servicio:

```env
ULTRAMSG_ENABLED=true
ULTRAMSG_INSTANCE_ID=instance12345
ULTRAMSG_TOKEN=tu_token_real
ULTRAMSG_TO=51997051720
```

Importante: `ULTRAMSG_TO` debe ir sin `+`. Ejemplo para Perú: `51997051720`.

## 3. Reconstruir

```bash
docker compose down
docker compose build --no-cache
docker compose up
```

## 4. Probar

1. Crea una dosis 3 minutos adelante.
2. No pulses “Ya la tomé”.
3. Espera que pase la tolerancia.
4. En los logs debe aparecer `marked_missed: 1`, `incidents_opened: 1`.
5. En el siguiente ciclo de Celery debe aparecer `process_notification_outbox ... {'processed': 1}`.
6. El familiar configurado en `ULTRAMSG_TO` debe recibir el WhatsApp.

## 5. Si no llega

- Verifica que la instancia de UltraMsg esté conectada.
- Verifica que `ULTRAMSG_TOKEN` sea real.
- Verifica que las variables estén en `celery-worker`, no solo en `backend`.
- Revisa la tabla/log `notification_deliveries`: si aparece `ultramsg_missing_config`, falta configuración; si aparece `http_...`, UltraMsg rechazó la petición.
