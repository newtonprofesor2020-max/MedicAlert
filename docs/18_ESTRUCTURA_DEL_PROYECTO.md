# 18 — Estructura del proyecto

```text
medguardian/
├── apps/
│   └── flutter_app/
│       ├── lib/
│       │   ├── app/
│       │   ├── core/
│       │   ├── features/
│       │   │   ├── auth/
│       │   │   ├── tenants/
│       │   │   ├── patients/
│       │   │   ├── medications/
│       │   │   ├── schedules/
│       │   │   ├── doses/
│       │   │   ├── incidents/
│       │   │   ├── notifications/
│       │   │   ├── reports/
│       │   │   ├── settings/
│       │   │   └── admin/
│       │   └── shared/
│       ├── test/
│       ├── integration_test/
│       ├── android/
│       ├── ios/
│       └── web/
├── backend/
│   ├── app/
│   │   ├── api/v1/
│   │   ├── application/
│   │   ├── domain/
│   │   ├── infrastructure/
│   │   ├── workers/
│   │   ├── core/
│   │   └── main.py
│   ├── migrations/
│   ├── tests/
│   ├── scripts/
│   ├── pyproject.toml
│   └── Dockerfile
├── database/
│   ├── rls/
│   ├── functions/
│   ├── seeds/
│   └── README.md
├── docker/
│   ├── nginx/
│   └── scripts/
├── docs/
├── scripts/
├── tests/
│   └── e2e/
├── .github/
│   └── workflows/
├── .env.example
├── docker-compose.yml
├── Makefile
├── IMPLEMENTATION_STATUS.md
├── TRACEABILITY_MATRIX.md
├── CHANGELOG.md
├── LICENSE
└── README.md
```

## Reglas

- un módulo no importa detalles internos de otro;
- infraestructura implementa interfaces del dominio;
- routers no contienen lógica compleja;
- modelos de API no son modelos ORM;
- código generado se versiona según política;
- archivos de configuración tienen propietarios claros;
- no crear carpetas “utils” indiscriminadas.
