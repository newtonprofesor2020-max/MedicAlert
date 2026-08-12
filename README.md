# MedGuardian SaaS

MedGuardian es un SaaS multi-tenant para coordinación de medicación, diseñado para pacientes, familiares, cuidadores y organizaciones. Esta entrega convierte la documentación recibida en un repositorio instalable con backend FastAPI, PostgreSQL, Redis, Celery worker/beat, migraciones Alembic, seed de desarrollo y frontend Flutter Web.

> Aviso médico: MedGuardian registra eventos declarados por usuarios. No prescribe, no recomienda dosis, no diagnostica, no valida ingestión real de medicamentos y no sustituye atención médica ni servicios de emergencia.

## Arranque rápido

### Linux/macOS

```bash
cp .env.example .env
docker compose up --build
```

### Windows PowerShell

```powershell
Copy-Item .env.example .env
docker compose up --build
```

Servicios locales:

- API: http://localhost:8000
- Swagger: http://localhost:8000/docs
- Frontend web: http://localhost:8080
- PostgreSQL: localhost:5432
- Redis: localhost:6379

## Credenciales demo

El seed crea un tenant, usuario, paciente, medicamento, horario y ocurrencias.

Para probar la API local sin Supabase, usa:

```http
Authorization: Bearer dev-owner
X-Tenant-ID: 11111111-1111-1111-1111-111111111111
```

En producción, configura Supabase Auth y desactiva el modo de desarrollo cambiando `APP_ENV=production`.

## Comandos

```bash
make up          # levanta todo
make down        # apaga y elimina contenedores
make migrate     # aplica migraciones
make seed        # seed idempotente
make test        # pruebas backend
make lint        # lint backend
make openapi     # exporta OpenAPI a docs/openapi.json
make logs        # logs de servicios
```

## Arquitectura

- `backend/`: API FastAPI modular con SQLAlchemy async, Alembic y Celery.
- `apps/flutter_app/`: aplicación Flutter Web/Mobile base con consumo real de API.
- `database/`: SQL, RLS y seeds.
- `docker/`: nginx y scripts de entrada.
- `docs/`: documentación fuente y manuales de entrega.

## Despliegue producción

1. Crear servicios administrados PostgreSQL/Supabase y Redis.
2. Configurar `.env` de producción con secretos reales.
3. Ejecutar migraciones en una ventana controlada.
4. Desplegar backend, worker, beat y frontend.
5. Ejecutar smoke tests: `/health/live`, `/health/ready`, `/api/v1/auth/me`.
6. Activar integraciones reales por variables de entorno.

## Integraciones

FCM, WhatsApp, correo y pagos están implementados como adaptadores configurables. Si las credenciales no existen o el proveedor está deshabilitado, la API responde con error explícito y registra la causa sanitizada; no simula entregas exitosas.

## Limitaciones honestas de esta entrega

- El frontend Flutter incluido es funcional para operación demo y navegación principal, pero no reemplaza el trabajo final de UX/UI de una app médica certificable.
- iOS requiere entorno macOS/Xcode para compilar.
- Las credenciales reales de Supabase, FCM, WhatsApp, SMTP y pagos deben ser provistas por el operador.
- Las políticas RLS están incluidas como base versionada; en Supabase deben revisarse con las claims JWT reales del proyecto.

## Licencia

MIT. Ver `LICENSE`.
