# 15 — Testing y QA

## Pirámide

- unitarias;
- integración;
- API;
- workers;
- widgets Flutter;
- end-to-end;
- smoke.

## Backend

### Unitarias

- recurrencia;
- timezone;
- cálculo de retraso;
- permisos;
- límites de plan;
- escalamiento;
- idempotencia.

### Integración

- repositorios PostgreSQL;
- RLS;
- Redis;
- outbox;
- Celery eager/test broker;
- migraciones.

### API

- auth;
- CRUD;
- errores;
- paginación;
- conflicto;
- aislamiento tenant;
- rate limit;
- OpenAPI.

## Frontend

- repositorios;
- serialización;
- estado;
- widgets;
- navegación;
- permisos;
- offline queue;
- reconciliación;
- accesibilidad básica.

## E2E críticos

1. familiar crea cuenta;
2. crea paciente;
3. crea medicamento y horario;
4. móvil recibe/sincroniza ocurrencia;
5. alarma local se programa;
6. paciente confirma offline;
7. sincroniza;
8. dashboard cambia;
9. caso no confirmado genera incidente;
10. cuidador reconoce;
11. reporte refleja evento.

## Matriz temporal

Probar:

- cambio de día;
- fin de mes;
- año bisiesto;
- timezone;
- horario de verano;
- fechas de inicio/fin;
- atraso;
- duplicación;
- reloj del dispositivo incorrecto.

## Integraciones externas

- contract tests;
- sandbox oficial cuando exista;
- webhook firmado;
- fallo 429;
- timeout;
- token inválido;
- reintento;
- deduplicación.

## Cobertura

- backend objetivo 80% global;
- 100% de ramas críticas de confirmación y autorización;
- frontend con cobertura priorizada en lógica;
- cobertura no sustituye pruebas E2E.

## Criterio de CI

No fusionar si:

- lint falla;
- tipos fallan;
- tests fallan;
- build falla;
- migraciones no aplican;
- OpenAPI cambia sin aprobación;
- secretos detectados.
