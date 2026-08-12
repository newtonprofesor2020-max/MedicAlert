# Manual de despliegue

## Local

```bash
cp .env.example .env
docker compose up --build
```

## Staging/Production

1. Crear PostgreSQL/Supabase y Redis dedicados.
2. Copiar `.env.example` a variables seguras del proveedor.
3. Definir `APP_ENV=production`.
4. Configurar `DATABASE_URL` y `DATABASE_SYNC_URL`.
5. Configurar Supabase Auth y Storage.
6. Construir imágenes backend/frontend.
7. Ejecutar `alembic upgrade head` una sola vez por release.
8. Desplegar backend, worker y beat con la misma versión.
9. Ejecutar smoke tests:
   - `GET /health/live`
   - `GET /health/ready`
   - `GET /api/v1/auth/me`
10. Activar integraciones reales de forma progresiva.

## Backups

- PostgreSQL: backup diario y antes de migraciones.
- Redis: no usar como fuente de verdad.
- Storage: retención de objetos privados según política legal local.
