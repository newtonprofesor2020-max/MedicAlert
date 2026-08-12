# Manual de rollback

1. Pausar despliegue de nuevos contenedores.
2. Mantener una copia de seguridad de base antes de migrar.
3. Si la migración es incompatible, restaurar backup y volver a la imagen anterior.
4. Si la migración es compatible, ejecutar `alembic downgrade -1` solamente después de validar impacto.
5. Reiniciar backend, worker, beat y frontend con el tag anterior.
6. Verificar `/health/ready`, logs de worker y dashboard.
7. Registrar incidente operativo en auditoría interna.
