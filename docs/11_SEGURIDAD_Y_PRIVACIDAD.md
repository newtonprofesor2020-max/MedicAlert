# 11 — Seguridad y privacidad

## Modelo de amenazas mínimo

Amenazas:

- acceso entre tenants;
- robo de tokens;
- exposición de fotos;
- escalamiento de privilegios;
- abuso de invitaciones;
- replay de confirmaciones;
- webhooks falsos;
- enumeración de pacientes;
- logs con datos sensibles;
- abuso de notificaciones;
- inyección;
- configuración insegura.

## Controles

- JWT validado;
- autorización por recurso;
- RLS;
- URLs firmadas de corta duración;
- rate limit;
- idempotencia;
- CSRF donde aplique;
- CORS allowlist;
- validación estricta;
- consultas parametrizadas;
- sanitización de salida;
- headers de seguridad;
- secretos en gestor de secretos;
- auditoría;
- rotación de credenciales;
- backups;
- mínimo privilegio.

## Datos sensibles

Clasificar:

- identidad;
- contacto;
- medicación;
- horarios;
- confirmaciones;
- ubicación;
- datos de salud opcionales.

Aplicar minimización y retención configurable.

## Ubicación

- desactivada por defecto;
- consentimiento explícito;
- finalidad visible;
- precisión limitada cuando sea suficiente;
- opción de revocar;
- no recopilar en segundo plano sin necesidad.

## Logs

No registrar:

- JWT;
- contraseñas;
- claves;
- contenido completo de salud;
- teléfonos sin enmascarar;
- payloads de webhooks sin filtrar.

## Auditoría

Registrar:

- creación/modificación de medicamento;
- cambios de horario;
- asignación de cuidadores;
- confirmaciones en nombre del paciente;
- acceso administrativo;
- exportaciones;
- cambios de plan;
- configuración de integraciones.

## Privacidad por diseño

- Storage privado;
- acceso temporal;
- datos separados por tenant;
- exportación y eliminación;
- política de retención;
- consentimiento;
- avisos claros;
- revisión legal antes de operar en una jurisdicción.

## Seguridad del móvil

- secure storage;
- bloqueo opcional por biometría/PIN;
- limpiar datos al cerrar sesión;
- evitar screenshots en pantallas sensibles cuando sea viable;
- certificate pinning evaluado, no impuesto sin estrategia de rotación.

## Incidentes

Debe existir un runbook para:

- revocar sesiones;
- rotar secretos;
- aislar integración;
- preservar logs;
- notificar internamente;
- recuperar;
- documentar causa.
