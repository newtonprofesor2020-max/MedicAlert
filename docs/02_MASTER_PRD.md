# 02 — Master PRD

## Objetivo

Construir la primera versión comercial de MedGuardian como SaaS multi-tenant para familias y organizaciones.

## Plataformas

- Flutter Android.
- Flutter iOS.
- Flutter Web para panel familiar y administración.
- Backend FastAPI.
- PostgreSQL administrado por Supabase en producción.
- Supabase Auth.
- Supabase Storage.
- Redis.
- Celery worker y Celery Beat.
- Firebase Cloud Messaging.
- WhatsApp Business Cloud API mediante adaptador.
- Correo mediante proveedor SMTP/API configurable.

## Épicas del MVP

### E01 — Autenticación y cuenta

- registro;
- inicio de sesión;
- cierre de sesión;
- recuperación de contraseña;
- verificación de correo;
- renovación de sesión;
- perfil;
- dispositivos activos;
- aceptación de términos.

### E02 — Organización y membresías

- organización familiar automática;
- invitación de familiares/cuidadores;
- roles;
- activación/desactivación;
- cambio de organización;
- aislamiento por tenant.

### E03 — Pacientes

- alta;
- edición;
- fotografía;
- zona horaria;
- idioma;
- datos de contacto;
- contactos de emergencia;
- estado activo;
- configuración de accesibilidad.

### E04 — Medicamentos

- nombre;
- presentación;
- dosis;
- instrucciones;
- fotografía;
- color/forma opcional;
- inventario opcional;
- fechas de inicio y fin;
- horario y recurrencia;
- notas;
- estado activo.

### E05 — Programación de dosis

- reglas horarias;
- generación de ocurrencias;
- soporte de zona horaria;
- cambios de horario con vigencia;
- prevención de duplicados;
- estado programada, vencida, confirmada, omitida, cancelada.

### E06 — Alarmas del paciente

- programación local;
- funcionamiento sin Internet;
- pantalla accesible;
- voz opcional mediante TTS del dispositivo;
- repetir;
- posponer dentro de límites configurados;
- confirmar;
- registrar hora real;
- sincronizar al recuperar conexión.

### E07 — Confirmación

- confirmación manual;
- idempotencia;
- dispositivo, hora y retraso;
- ubicación opcional con consentimiento;
- nota opcional;
- estado sincronizado/no sincronizado.

### E08 — Escalamiento

- política por paciente;
- pasos temporizados;
- cuidadores ordenados;
- canales configurables;
- creación de incidente;
- reconocimiento por cuidador;
- cierre;
- escalamiento automático;
- reintentos.

### E09 — Panel familiar

- resumen del día;
- línea de tiempo;
- pacientes;
- medicamentos;
- cumplimiento;
- incidentes;
- notificaciones;
- reportes;
- configuración.

### E10 — Reportes

- período;
- paciente;
- cumplimiento;
- dosis omitidas;
- retraso promedio;
- incidentes;
- exportación CSV y PDF;
- Excel opcional dentro del MVP si no retrasa la entrega.

### E11 — Administración

- usuarios;
- organizaciones;
- planes;
- suscripciones;
- salud de integraciones;
- auditoría;
- trabajos fallidos;
- métricas básicas;
- soporte sin acceso indiscriminado a datos clínicos.

## Fuera del MVP

- reconocimiento visual de pastillas por IA;
- reconocimiento facial;
- confirmación biométrica;
- smartwatch;
- integración con equipos médicos;
- llamadas automáticas a emergencias;
- prescripción electrónica;
- recomendación médica;
- ajuste automático de dosis;
- mercado de farmacias;
- diagnóstico.

## Requisitos no funcionales

- API versionada `/api/v1`;
- Swagger/OpenAPI;
- migraciones reproducibles;
- RLS en Supabase;
- idempotencia;
- observabilidad;
- pruebas automáticas;
- accesibilidad;
- internacionalización preparada;
- manejo de zona horaria y horario de verano;
- cifrado en tránsito;
- secretos por variables de entorno;
- backups documentados;
- política de retención;
- rate limiting;
- auditoría.

## Restricción médica

MedGuardian registra y comunica eventos declarados por usuarios. No debe:

- recomendar dosis;
- interpretar interacciones;
- modificar prescripciones;
- afirmar que una pastilla fue ingerida solo porque se pulsó un botón;
- sustituir atención médica.
