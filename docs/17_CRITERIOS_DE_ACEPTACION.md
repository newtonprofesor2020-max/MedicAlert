# 17 — Criterios de aceptación

El producto no se considera terminado hasta cumplir todos los puntos aplicables.

## Instalación

- [ ] `docker compose up --build` levanta el entorno.
- [ ] migraciones se aplican.
- [ ] seed de desarrollo es opcional e idempotente.
- [ ] README contiene Windows, Linux y macOS.
- [ ] `.env.example` está completo.

## Backend

- [ ] `/health/live` responde.
- [ ] `/health/ready` valida DB y Redis.
- [ ] Swagger está disponible.
- [ ] OpenAPI se exporta.
- [ ] todos los endpoints documentados existen.
- [ ] validación y errores son uniformes.
- [ ] rate limit usa Redis.
- [ ] idempotencia funciona.
- [ ] workers y scheduler procesan tareas.
- [ ] no hay TODO/FIXME/mocks productivos.

## Datos

- [ ] migraciones reproducibles.
- [ ] índices y constraints.
- [ ] RLS.
- [ ] aislamiento de tenant probado.
- [ ] Storage privado.
- [ ] auditoría.
- [ ] timestamps y timezone correctos.

## Frontend

- [ ] Flutter analiza sin errores.
- [ ] web compila.
- [ ] Android compila.
- [ ] iOS queda configurado y compila en entorno compatible.
- [ ] todas las rutas funcionan.
- [ ] todos los botones tienen acción.
- [ ] estados loading/empty/error/offline.
- [ ] CRUD consume API real.
- [ ] sesión segura.
- [ ] accesibilidad mínima.

## Alarmas

- [ ] ocurrencias se sincronizan.
- [ ] alarmas locales se programan.
- [ ] confirmación funciona sin Internet.
- [ ] cola sincroniza después.
- [ ] reinicio/cambio de horario no duplica.
- [ ] permisos denegados se muestran claramente.

## Escalamiento

- [ ] falta de confirmación crea incidente.
- [ ] pasos respetan tiempos.
- [ ] confirmación cierra incidente según política.
- [ ] cuidador puede reconocer.
- [ ] deliveries quedan registrados.
- [ ] reintentos no duplican.

## Integraciones

- [ ] FCM real con credenciales válidas.
- [ ] WhatsApp real con credenciales válidas y plantilla válida.
- [ ] correo real con credenciales válidas.
- [ ] sin credenciales, falla explícitamente y no finge éxito.
- [ ] webhooks verifican firma.

## Seguridad

- [ ] acceso entre tenants denegado.
- [ ] roles probados.
- [ ] secretos fuera del repo.
- [ ] logs sanitizados.
- [ ] URLs de Storage expiran.
- [ ] auditoría de acciones sensibles.

## QA

- [ ] tests unitarios.
- [ ] tests integración.
- [ ] tests API.
- [ ] tests Flutter.
- [ ] E2E crítico.
- [ ] CI verde.
- [ ] cobertura backend ≥ 80% o excepción documentada.

## Entrega

- [ ] repositorio limpio.
- [ ] changelog.
- [ ] licencia.
- [ ] arquitectura actualizada.
- [ ] matriz de trazabilidad.
- [ ] inventario de variables.
- [ ] manual de despliegue.
- [ ] manual de rollback.
- [ ] limitaciones conocidas honestas.
