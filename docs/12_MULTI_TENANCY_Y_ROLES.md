# 12 — Multi-tenancy y roles

## Tenant

Cada familia u organización es un tenant.

Un usuario puede pertenecer a varios tenants.

## Roles

### Platform admin

Opera la plataforma. No obtiene acceso implícito a información detallada de pacientes.

### Tenant owner

Gestiona facturación, miembros y configuración.

### Tenant admin

Gestiona pacientes, cuidadores y operación.

### Caregiver

Ve pacientes asignados, recibe alertas y puede actuar según permisos.

### Family member

Ve pacientes autorizados y reportes.

### Patient

Ve sus dosis y confirma.

### Viewer

Solo lectura limitada.

## Matriz resumida

| Acción | Owner/Admin | Caregiver | Family | Patient | Viewer |
|---|---:|---:|---:|---:|---:|
| Gestionar tenant | Sí | No | No | No | No |
| Invitar miembros | Sí | No | No | No | No |
| Crear paciente | Sí | Según permiso | No | No | No |
| Editar medicamento | Sí | Según permiso | No | No | No |
| Ver dosis | Sí | Asignadas | Autorizadas | Propias | Autorizadas |
| Confirmar | Sí auditado | Según permiso | No | Propias | No |
| Atender incidente | Sí | Sí | Según permiso | No | No |
| Exportar reporte | Sí | Según permiso | Según permiso | Propio | No |

## Aislamiento

Toda consulta debe incluir tenant resuelto desde membresía. No aceptar un `tenant_id` sin comprobar relación.

## Invitaciones

- token aleatorio;
- expiración;
- un solo uso;
- email/phone objetivo;
- role permitido;
- auditoría;
- revocación.

## Límites de plan

Aplicar en backend:

- pacientes máximos;
- miembros;
- canales;
- retención;
- exportaciones;
- organizaciones.

El frontend solo refleja límites; no es el control principal.

## Organizaciones empresariales

Preparar:

- unidades o equipos;
- administradores delegados;
- pacientes asignados;
- branding;
- facturación por asiento/paciente.

No es obligatorio implementar jerarquía compleja en MVP, pero el modelo no debe impedirla.
