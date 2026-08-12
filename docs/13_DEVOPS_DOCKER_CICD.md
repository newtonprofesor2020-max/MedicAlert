# 13 — DevOps, Docker y CI/CD

## Contenedores locales

`docker-compose.yml` debe incluir:

- postgres local para desarrollo, mediante profile;
- redis;
- backend;
- celery-worker;
- celery-beat;
- frontend-web;
- servicio opcional de correo local;
- migraciones como comando controlado.

Producción puede usar Supabase PostgreSQL y servicios administrados.

## Dockerfiles

### Backend

- multi-stage;
- usuario no root;
- dependencias bloqueadas;
- healthcheck;
- imagen mínima;
- sin secretos.

### Frontend web

- build Flutter web;
- servidor estático;
- configuración runtime o build documentada;
- headers.

## Comandos

- `make up`;
- `make down`;
- `make migrate`;
- `make seed`;
- `make test`;
- `make lint`;
- `make openapi`;
- `make logs`.

Equivalentes para Windows en documentación.

## CI

Pipelines:

### Backend

- instalar;
- lint;
- typecheck;
- test;
- cobertura;
- verificar migraciones;
- construir imagen;
- escaneo básico.

### Flutter

- format;
- analyze;
- test;
- build web;
- build Android debug/release cuando existan credenciales;
- pruebas de widgets.

### Integración

- levantar PostgreSQL/Redis;
- aplicar migraciones;
- ejecutar tests API;
- validar OpenAPI;
- prueba de worker.

## CD

- despliegue backend;
- migración con paso seguro;
- despliegue worker/beat;
- despliegue web;
- smoke tests;
- rollback documentado.

## Versionado

- SemVer;
- tags;
- changelog;
- migraciones compatibles;
- versión de API.

## Entornos

- local;
- test;
- staging;
- production.

No compartir base, Redis ni credenciales entre entornos.

## Seed

Solo desarrollo:

- tenant demo;
- usuarios demo;
- paciente demo;
- medicamentos;
- ocurrencias.

Debe ser idempotente y estar deshabilitado en producción.
