# Hallazgos altos

## T4-02 · `restoreBackup` no aplica la normalización de excepciones de v9

**Severidad:** P1 · Alto<br>
**Área:** backup / restore de datos legacy<br>
**Estado:** confirmado con dos sondas sobre payload v8.

### Ubicación

- `lib/core/services/backup_service.dart:163-240` · `restoreBackup`: valida el payload, crea copia de seguridad, borra las tablas e inserta las filas del JSON.
- `lib/core/services/backup_service.dart:195-203` · inserta `schedule_exceptions` fila por fila con `txn.insert`, sin deduplicar ni excluir solapamientos.
- `lib/core/services/backup_service.dart:242-279` · `_validatePayload` solo comprueba formato, versión y que existan las tablas; no valida invariantes.
- `lib/database/app_database.dart:399-421` · la limpieza de solapamientos/duplicados solo vive en `_migrateV9` (`oldVersion < 9`), que no se ejecuta al restaurar.
- `lib/database/app_database.dart:663-666` · el índice único `idx_exceptions_unique` sobre `(date, COALESCE(shift_template_id, '*'))` rechaza duplicados exactos, pero permite global + plantilla.

### Síntoma A: backup v8 con excepciones duplicadas exactas → restore falla

La versión 8 no tenía el índice único y podía contener dos excepciones mismas fecha/alcance. Al restaurar ese JSON en v9, la primera fila se inserta y la segunda choca con el índice:

```text
RESTORE-DUP right=false
message=No se pudo restaurar la copia: SqfliteFfiException(sqlite_error: 2067,
  ... UNIQUE constraint failed: index 'idx_exceptions_unique' ...
  parameters: dup-b, 2027-01-10, tpl-1, Duplicate legacy B ...)
rows=0
```

La transacción se revierte y los datos previos quedan intactos, pero el usuario **no puede restaurar su backup** y no hay diagnóstico de qué excepción sobra. El mismo fallo aplica a la restauración desde Google Drive, que llama a `restoreBackup`.

### Síntoma B: backup v8 con global + específica → restore conserva ambas

La sonda con una excepción global y otra por plantilla en la misma fecha:

```text
RESTORE-OVERLAP right=true
rows=[{id: global, date: 2027-01-10, shift_template_id: null},
      {id: specific, date: 2027-01-10, shift_template_id: tpl-1}]
```

El restore acepta el backup y deja el estado que `_migrateV9` y `_findDuplicate` prohíben para nuevas inserciones. La UI muestra dos excepciones para la misma fecha; borrar una deja la otra y el estado sigue ambiguo.

### Impacto

- Un backup antiguo con excepciones duplicadas se vuelve irrestaurable; el usuario queda atrapado con el error de SQLite.
- Un backup con solapamiento global/plantilla reintroduce datos que la migración v9 elimina.
- La regla de normalización está duplicada solo en la migración; restore es una segunda puerta de entrada que no la aplica.
- Los tests de restore v8 existentes (`v6_product_decisions_integration_test.dart`) quitan claves de notificación y prueban defaults, pero no incluyen excepciones legacy.

### Causa raíz

`_migrateV9` y `restoreBackup` tratan los datos de excepción por separado. El restore asume que el payload ya cumple las invariantes de la versión actual, pero acepta explícitamente copias de versiones anteriores (`schemaVersion <= currentVersion`) que no las cumplen.

### Recomendación

1. En `restoreBackup`, antes de insertar `schedule_exceptions`, normalizar la lista en Dart:
   - eliminar duplicados exactos por `(date, COALESCE(shift_template_id, '*'))`,
   - si hay una global y una o más específicas para la misma fecha, conservar solo la global (misma regla que `_migrateV9`).
2. Alternativamente, insertar en una tabla temporal y ejecutar un helper SQL compartido con `_migrateV9` antes de crear/verificar el índice; la normalización en Dart es más simple y evita el conflicto de inserción.
3. Aplicar la misma normalización si en el futuro se agregan otras invariantes de versión (por ejemplo `AUDITADO + PENDIENTE`).
4. Tests:
   - restore de payload v8 con dos excepciones idénticas → `Right`, una fila conservada;
   - restore de payload v8 con global + específica → `Right`, solo global;
   - restore de payload v8 con `schemaVersion` 10 → sigue rechazado sin tocar datos.

### Criterio de aceptación

Tras restaurar cualquier backup v8/v9:

```sql
-- 0 filas
SELECT date, shift_template_id, COUNT(*) FROM schedule_exceptions
GROUP BY date, COALESCE(shift_template_id, '*') HAVING COUNT(*) > 1;

-- 0 filas
SELECT date FROM schedule_exceptions
GROUP BY date
HAVING SUM(shift_template_id IS NULL) > 0
   AND SUM(shift_template_id IS NOT NULL) > 0;
```
