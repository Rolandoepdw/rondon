# Hallazgos bajos

## T-05 · `addException` acepta fechas pasadas y deja turno + excepción

**Severidad:** P3 · Bajo<br>
**Área:** repositorio de excepciones<br>
**Estado:** confirmado con sonda; la UI usa la ruta segura, pero el contrato del repositorio sigue abierto.

### Ubicación

- `lib/features/shifts/data/repositories/schedule_exception_repository_impl.dart:44-64` · `addException` solo comprueba duplicado e inserta.
- `lib/features/shifts/data/repositories/schedule_exception_repository_impl.dart:183-194` · la validación “solo fechas futuras” está dentro de `_preview`, usada por `previewCleanup` y `createExceptionWithCleanup`.
- `lib/features/shifts/domain/repositories/schedule_exception_repository.dart:25` · el método sigue expuesto en la interfaz.

### Síntoma

La sonda `probe_exception_past_test.dart`, con reloj fijo en `2026-12-12`, crea una excepción para `2026-12-02`:

```text
PAST preview.canApply=false reason=Las excepciones solo se pueden crear para fechas futuras...
PAST addException right=true value=RIGHT
PAST createExceptionWithCleanup right=false value=LEFT:Las excepciones solo se pueden crear...
PAST exceptions=[{date: 2026-12-02, reason: Alta directa en el pasado}]
PAST shifts=[{id: past-a, date: 2026-12-02}, {id: past-b, date: 2026-12-03}]
PAST bypassed=true cleanupBlocked=true
```

La UI (`ScheduleExceptionsPage`) llama a `previewCleanup` y `createExceptionWithCleanup`, así que el flujo visible está protegido. El problema es que `addException` sigue siendo una puerta trasera para tests, importaciones o código futuro. Además, deja la excepción y el turno, que es justo el estado que el invariante 10 del SQL de la segunda auditoría detecta.

### Impacto

- Un llamador que use `addException` puede crear una excepción pasada sin limpiar el turno.
- El test de integración `v6_product_decisions_integration_test.dart` usa `addException` para preparar escenarios; no prueba la regla de fecha.
- La regla de negocio no tiene un único punto de verdad.

### Recomendación

- Mover la validación de fecha a un helper compartido y llamarlo desde `addException`, `previewCleanup` y `createExceptionWithCleanup`.
- Si `addException` debe seguir existiendo para fixtures, marcarlo como “solo tests” o hacerlo privado y exponer solo la ruta con limpieza.
- Añadir test de `addException` con ayer/hoy → `Left` y sin fila nueva.

### Criterio de aceptación

```sql
SELECT e.id, s.id
FROM schedule_exceptions e
JOIN scheduled_shifts s ON s.date = e.date
  AND (e.shift_template_id IS NULL OR e.shift_template_id = s.shift_template_id);
-- 0 filas
```

---

## T-06 · La migración v9 conserva excepciones solapadas de v8

**Severidad:** P3 · Bajo<br>
**Área:** migración v9 / excepciones<br>
**Estado:** confirmado simulando una base v8 con dos alcances en la misma fecha.

### Ubicación

- `lib/database/app_database.dart:311-322` · la migración v9 elimina duplicados agrupando por `date, COALESCE(shift_template_id, '*')` y crea el índice único.
- `lib/database/app_database.dart:159-176` · `_findDuplicate` considera solapados un global y uno por plantilla, pero solo al insertar.
- `lib/database/app_database.dart:662-666` · el índice único permite `(date, NULL)` y `(date, 'tpl-1')` a la vez.

### Síntoma

Una base v8 puede contener una excepción global y otra por plantilla para la misma fecha. La migración v9:

1. no las considera duplicadas (las claves son distintas),
2. crea el índice único sin error (las claves son distintas),
3. deja ambas filas.

La sonda `probe_exception_overlap_test.dart` parte de una base v9, inserta ambas, baja `user_version` a 8 y reabre para forzar la migración:

```text
OVERLAP version=9 rows=[
  {id: global, date: 2027-01-10, shift_template_id: null},
  {id: specific, date: 2027-01-10, shift_template_id: tpl-1}
]
OVERLAP index=[{name: idx_exceptions_unique,
  sql: CREATE UNIQUE INDEX idx_exceptions_unique
       ON schedule_exceptions(date, COALESCE(shift_template_id, '*'))}]
```

### Impacto

- Datos legacy siguen violando la regla que la app aplica a nuevas excepciones.
- La UI puede mostrar dos excepciones para la misma fecha; borrar una deja la otra y el comportamiento no es evidente.
- No hay corrupción de turnos por sí sola, pero sí ambigüedad y trabajo duplicado.

### Recomendación

- En `_migrateV9`, agrupar por `date` y, si hay un global y uno por plantilla, conservar el global o el más específico según la regla de producto y eliminar el resto.
- Añadir un test de migración v8 con ambos alcances.
- Alternativa: impedir el solapamiento con una tabla normalizada o con una columna “scope” calculada.

### Criterio de aceptación

```sql
SELECT date
FROM schedule_exceptions
GROUP BY date
HAVING SUM(CASE WHEN shift_template_id IS NULL THEN 1 ELSE 0 END) > 0
   AND SUM(CASE WHEN shift_template_id IS NOT NULL THEN 1 ELSE 0 END) > 0;
-- 0 filas
```

---

## T-07 · El backup se etiqueta con `schemaVersion = 8` aunque la base es v9

**Severidad:** P3 · Bajo<br>
**Área:** backup/export<br>
**Estado:** confirmado con sonda.

### Ubicación

- `lib/core/services/backup_service.dart:30` · `static const schemaVersion = 8;`
- `lib/database/app_database.dart:43` · `version: 9`.
- `lib/core/services/backup_service.dart:249-256` · `_validatePayload` rechaza `schemaVersion > 8`.

### Síntoma

La sonda `probe_backup_collision_test.dart` crea un backup real y compara el metadato con la versión de la base:

```text
COLLISION ... dbVersion=9 payloadSchema=8
```

El backup contiene columnas v9 (`display_order`, `shift_snapshot_id`, `target_shift_snapshot_id`) y se restaura correctamente porque el restore hace los backfills, pero el archivo declara schema 8.

### Impacto

- Un backup v9 no se identifica como tal; la compatibilidad se basa en un número obsoleto.
- Si en el futuro se olvida actualizar la constante, una app v9 podría aceptar un backup de una versión posterior y fallar a medias.
- Dificulta diagnosticar restores y auditorías de datos.

### Recomendación

- Etiquetar con `await db.getVersion()` al crear el backup, o subir la constante a 9 y mantenerla sincronizada con `AppDatabase`.
- Validar contra la versión real de la base, no contra una constante duplicada.
- Añadir test: `payload['schemaVersion'] == db.getVersion()`.
- Mantener el backfill actual para backups antiguos.

### Criterio de aceptación

Un backup creado por la app v9 declara `schemaVersion: 9`; un backup v8 sigue restaurándose con backfills.
