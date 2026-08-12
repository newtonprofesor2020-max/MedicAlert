# 03 — Alcance MVP y roadmap

## MVP obligatorio

### Núcleo funcional

- autenticación;
- organización familiar;
- pacientes;
- cuidadores;
- medicamentos;
- horarios recurrentes;
- ocurrencias de dosis;
- alarmas locales;
- confirmación offline/online;
- sincronización;
- dashboard diario;
- alertas push;
- alertas WhatsApp;
- correo como respaldo;
- incidentes y escalamiento;
- reportes;
- auditoría;
- panel administrador básico;
- planes y límites;
- integración de pagos preparada mediante interfaz, sin fingir transacciones.

## Fase 1.1

- inventario y aviso de pocas unidades;
- citas médicas;
- datos de presión, glucosa, peso, oxígeno y temperatura como registros manuales;
- plantillas avanzadas de mensajes;
- exportación Excel;
- modo organización ampliado.

## Fase 2

- escaneo de código QR;
- reconocimiento de envase;
- confirmación con fotografía;
- smartwatch;
- llamadas automáticas;
- reglas predictivas;
- white-label.

## Matriz MoSCoW

### Must

- todas las funciones del núcleo MVP;
- Docker;
- Swagger;
- migraciones;
- pruebas;
- RLS;
- alarmas offline;
- confirmación idempotente;
- escalamiento;
- integración frontend-backend.

### Should

- TTS;
- tema oscuro;
- importación CSV;
- exportación PDF;
- métricas administrativas.

### Could

- Excel;
- ubicación en confirmación;
- inventario;
- posponer configurable;
- branding por organización.

### Won’t en MVP

- diagnóstico;
- IA de reconocimiento;
- smartwatch;
- emergencias públicas;
- dosificación automática.

## Política de alcance

Una función “preparada” debe tener:

- interfaz o contrato estable;
- configuración;
- documentación;
- pruebas del contrato;
- estado visible como no habilitada.

No debe aparecer como plenamente operativa si depende de credenciales o aprobaciones no suministradas.
