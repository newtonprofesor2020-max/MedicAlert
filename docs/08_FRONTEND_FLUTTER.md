# 08 — Frontend Flutter

## Arquitectura

- Clean Architecture pragmática;
- Riverpod;
- GoRouter;
- Dio;
- Freezed/Json Serializable;
- Drift o SQLite para datos offline;
- secure storage para tokens;
- módulos por feature;
- repositorios con fuente remota y local.

## Aplicaciones

Un único workspace Flutter puede compartir núcleo y definir experiencias por rol:

- móvil paciente;
- móvil familiar/cuidador;
- web familiar/administración.

## Pantallas obligatorias

### Acceso

- splash;
- onboarding;
- login;
- registro;
- verificar correo;
- recuperar contraseña;
- restablecer contraseña;
- selector de organización.

### Familiar/cuidador

- dashboard;
- lista de pacientes;
- crear/editar paciente;
- detalle;
- cuidadores;
- lista de medicamentos;
- crear/editar medicamento;
- horario;
- vista calendario/línea de tiempo;
- incidentes;
- notificaciones;
- reportes;
- miembros/invitaciones;
- perfil;
- configuración;
- planes/suscripción;
- ayuda;
- privacidad y términos.

### Paciente

- “Próxima dosis”;
- alarma de dosis;
- confirmación;
- posponer;
- historial;
- estado de sincronización;
- configuración de sonido, vibración, voz y accesibilidad;
- contacto de ayuda.

### Administrador

- tenants;
- usuarios;
- planes;
- integraciones;
- jobs;
- auditoría;
- métricas.

## Estados obligatorios por pantalla

- loading;
- empty;
- success;
- validation error;
- permission denied;
- offline;
- stale data;
- retry;
- provider unavailable.

## Reglas UX para adultos mayores

- tipografía escalable;
- contraste alto;
- botones grandes;
- texto directo;
- no depender solo del color;
- confirmaciones claras;
- evitar gestos ocultos;
- soporte de lector de pantalla;
- vibración y audio configurables;
- área táctil amplia;
- no mostrar información médica innecesaria en lock screen.

## Flujo de alarma

1. identificar ocurrencia local;
2. mostrar nombre, dosis, instrucciones y foto;
3. ofrecer “Ya la tomé”;
4. ofrecer “Posponer” si la política lo permite;
5. guardar evento local primero;
6. actualizar UI inmediatamente;
7. sincronizar;
8. mostrar estado pendiente de sincronización si no hay Internet;
9. reconciliar con respuesta del servidor.

## Offline

Base local con:

- pacientes mínimos asignados;
- medicamentos;
- ocurrencias futuras;
- confirmaciones pendientes;
- configuración;
- versión de sincronización.

No guardar datos de otros tenants sin necesidad.

## Manejo de sesión

- tokens en almacenamiento seguro;
- refresh mediante Supabase SDK;
- cierre por revocación;
- limpieza selectiva al cambiar de usuario;
- no registrar tokens en logs.

## Web responsiva

Breakpoints:

- móvil;
- tablet;
- escritorio.

El panel web debe usar navegación lateral en escritorio y navegación compacta en móvil.

## Integración real

Cada pantalla CRUD debe:

- llamar API;
- mostrar errores;
- actualizar cache;
- soportar reintento;
- respetar permisos;
- no usar listas hardcodeadas salvo catálogos locales explícitos.

## Tema

- claro;
- oscuro;
- tamaño de fuente;
- idioma preparado;
- componentes reutilizables.
