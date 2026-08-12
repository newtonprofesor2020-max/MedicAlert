# Inventario de variables

Ver `.env.example` para valores completos. Grupos principales:

- APP: nombre, versión, prefijo API, CORS.
- DATABASE: conexión async y sync para Alembic.
- SUPABASE: URL, Auth, Storage y service role.
- REDIS/CELERY: broker, backend y cache.
- SECURITY: idempotencia, rate limit y expiración de URLs firmadas.
- FIREBASE: proyecto y credenciales para FCM.
- WHATSAPP CLOUD API: credenciales y verificación.
- EMAIL: SMTP/API provider.
- PAYMENTS: Stripe o MercadoPago.
- OBSERVABILITY: Sentry, OTEL y métricas.
- FRONTEND: API base y llaves públicas.
