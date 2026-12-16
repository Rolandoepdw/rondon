# Hallazgos bajos

## T4-06 · Decisiones v2 incompatibles abortan la migración sin ruta de recuperación en la app

**Severidad:** P3 · Bajo (operabilidad; el aborto deliberado es preferible a perder una decisión)<br>
**Área:** migración v2 / manejo de errores<br>
**Estado:** comportamiento confirmado por el test existente y por el código.

### Ubicación

- `lib/database/app_database.dart:349-356` · `_mergeDuplicateAssignments` lanza `StateError` si keeper y duplicado tienen decisiones distintas para el mismo vecino.
- `lib/database/app_database.dart:36-52` · `_initDB` registra y relanza la excepción; no hay estrategia de reparación.
- `lib/features/shifts/data/repositories/shift_repository_impl.dart:118-119` · los repositorios convierten la excepción en `DatabaseFailure(e.toString())`.
- `test/database/v2_migration_test.dart` · `v2 consolidation aborts and rolls back when decisions conflict` verifica que la base queda en versión 2 y las filas intactas.

### Síntoma

Una base v2 con dos turnos duplicados auditados donde el mismo vecino es `PRESENTE` en uno y `FALTA` en el otro hace que la migración aborte y haga rollback. La base queda en versión 2.

Al abrir la app:

- `loadDashboard` falla con un mensaje del tipo `Bad state: No se puede consolidar el turno ... hay decisiones de asistencia incompatibles ...`.
- Cualquier operación que abra la base vuelve a intentar la migración y vuelve a fallar.
- La pantalla de backup/restore también necesita la base, así que no se puede exportar desde la app; no hay pantalla de reparación.
- El mensaje contiene el id interno del turno y el vecino, pero no ofrece opciones ni indica cómo resolverlo.

### Impacto

- El usuario con ese estado no puede usar la app ni exportar/restaurar desde ella.
- El rollback evita perder datos, pero la única salida es editar la base con una herramienta externa.
- El test solo cubre el rollback; no hay test de mensaje de dominio ni de ruta de recuperación.

### Recomendación

- No cambiar el rollback (es la opción segura), pero sí la experiencia:
  - capturar el error de migración en una pantalla de arranque que explique el conflicto y permita elegir una política o exportar la base;
  - o registrar el conflicto en un archivo/log visible y ofrecer “abrir copia de la base”.
- Si producto acepta una política de resolución, documentarla (por ejemplo, conservar la decisión del turno con `AUDITADO` más reciente) y dejar de abortar.
- Convertir `StateError` en una excepción de dominio con mensaje limpio para no mostrar `Bad state:` en la UI.
- Añadir test de que el error de migración no deja una conexión abierta a medias y que un segundo intento no corrompe la base (el test actual ya verifica versión 2 y filas).

### Criterio de aceptación

Ante decisiones incompatibles, el usuario ve un mensaje comprensible y tiene al menos una vía para conservar/exportar sus datos; la base no queda en un estado que la app no pueda abrir ni explicar.
