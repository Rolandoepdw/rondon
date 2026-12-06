# Hallazgos altos (P1)

---

## S-02 · El historial de cambios queda ilegible después de borrar un turno

**Severidad:** P1 · Alto  
**Decisión relacionada:** D-021 (historial filtrable) y D-027 (el log sobrevive al borrado con `shift_id` nullable).

### Ubicación

- `lib/features/shifts/domain/entities/schedule_change_log_entry.dart:63-80`:
  ```dart
  shiftId: map['shift_id'] as String,
  ```
- `lib/features/shifts/data/repositories/shift_repository_impl.dart:819-844`, que selecciona `l.shift_id` (nullable) y mapea `ScheduleChangeLogEntry.fromMap`.
- `lib/features/shifts/presentation/pages/change_log_page.dart:67-95`, que consume `getChangeLog`.

### Síntoma

`deleteShift` y `createExceptionWithCleanup` insertan un `DELETE_SHIFT` y luego borran el turno. La FK `schedule_change_log.shift_id ON DELETE SET NULL` deja el `shift_id` en `NULL`. El modelo lo castea a `String` no nulo y lanza:

```text
type 'Null' is not a subtype of type 'String' in type cast
```

`getChangeLog` captura la excepción y devuelve `Left(DatabaseFailure(...))`. La pantalla de historial muestra el error y no renderiza ninguna fila, ni siquiera las que sí tienen `shift_id`.

Además, el filtro `getChangeLog(shiftId: '...')` no encuentra el turno borrado porque solo compara `shift_id`/`target_shift_id`, que ya son `NULL`; la fecha está en `shift_date`, pero no se usa para el filtro.

### Evidencia

```text
ADD applied=true
DELETE right=true
RAW rows=[
  {action: ADD, shift_id: null, shift_date: 2026-12-16},
  {action: DELETE_SHIFT, shift_id: null, shift_date: 2026-12-16}
]
GET-CHANGE-LOG right=false
entries=LEFT:type 'Null' is not a subtype of type 'String' in type cast
GET-CHANGE-LOG-BY-SHIFT right=true entries=0
ENTRY error=type 'Null' is not a subtype of type 'String' in type cast
```

Reproducción: `tools/probes/probe_change_log_null_test.dart`.

### Impacto

- La pantalla de historial deja de funcionar en cuanto se usa “Eliminar turno” o una excepción que limpie turnos.
- El log está en la base, pero el operador no puede auditarlo: contradice el objetivo de D-027.
- Cualquier test/consumer que llame `getChangeLog` recibe un `Left` genérico.
- Un backup restaurado con logs de turnos borrados también rompe la pantalla.

### Recomendación

1. Cambiar `ScheduleChangeLogEntry.shiftId` a `String?` y `fromMap` a `map['shift_id'] as String?`.
2. Añadir un test de modelo con `shift_id: null`.
3. Añadir un test de integración:
   - crear turno, asignar, borrar turno;
   - `getChangeLog()` debe ser `Right` y contener al menos `DELETE_SHIFT`;
   - la pantalla debe renderizar “Se eliminó un turno”.
4. Para el filtro por turno borrado:
   - usar `(l.shift_id = ? OR l.target_shift_id = ? OR (l.shift_id IS NULL AND l.shift_date = ?))`, pasando también la fecha si se conoce; o
   - añadir un `shift_snapshot_id` estable que no se anule.
5. Considerar `NOT NULL` en el snapshot de fecha/template y permitir `shift_id` nulo solo como referencia viva.

### Test que falta

- `getChangeLog` global después de borrar.
- `getChangeLog(shiftId: ...)` después de borrar.
- `ChangeLogPage` con una fila `DELETE_SHIFT`.
- Backup/restore con `shift_id` nulo.

---

## S-03 · El dashboard y los recordatorios cargan todo el histórico con N+1

**Severidad:** P1 · Alto  
**Decisión relacionada:** D-030 (recordatorios al arrancar y tras cambios), R-12 (no ocultar auditorías antiguas).

### Ubicación

- `lib/features/shifts/presentation/cubit/shifts_cubit.dart:133-192`:
  ```dart
  final historyStart = DateTime(2000);
  final results = await Future.wait([
    repository.getShiftsByDateRange(today, today),
    repository.getShiftsByDateRange(historyStart, yesterday),
  ]);
  ```
- `lib/features/notifications/data/reminder_coordinator.dart:54-66`:
  ```dart
  final pastResult = await shiftRepository.getShiftsByDateRange(
    DateTime(2000),
    yesterday,
  );
  ```
- `lib/features/shifts/data/repositories/shift_repository_impl.dart:38-59`: por cada turno hace una consulta de asignaciones y otra de plantilla.
- `lib/main.dart:44-48`: `await ReminderCoordinator.reschedule()` **antes de `runApp`**.

### Síntoma

Cada arranque y cada cambio que dispare `reschedule` carga **todos** los turnos desde el año 2000, incluyendo auditorías cerradas, y para cada uno ejecuta consultas adicionales. El dashboard hace lo mismo para calcular pendientes y el recordatorio matutino. El trabajo se repite en el arranque antes de mostrar la UI.

### Evidencia

Sonda con 300 turnos y 3 plantillas:

```text
PERF shifts=300 elapsedMs=188
```

Son ~600 consultas para 300 turnos. Con 3.000 turnos la extrapolación es ~1,9 s solo de lectura, sin contar asignaciones, UI ni móvil. El arranque además espera `reschedule()` antes de `runApp`.

Reproducción: `tools/probes/probe_performance_test.dart`.

### Impacto

- Arranque lento y sensación de app congelada.
- Consumo de batería/IO en cada cambio.
- Memoria para listas de turnos y asignaciones que no se van a mostrar.
- En Android/iOS el coste por consulta es mayor que en FFI de escritorio.

### Recomendación

1. **No cargar todo el histórico.** Para pendientes, una consulta dedicada:
   ```sql
   SELECT s.* FROM scheduled_shifts s
   WHERE s.date < :today AND s.status != 'AUDITADO'
   ORDER BY s.date DESC
   LIMIT :limit OFFSET :offset
   ```
   con `idx_shifts_date`/estado y un contador aparte.
2. Para el dashboard, cargar solo los turnos de hoy (con un join batch de asignaciones/plantilla) y el **conteo** de pendientes; la lista completa se pide al abrir “Ver todas”.
3. Para recordatorios, usar el mismo conteo, no la lista completa.
4. Batch: `getShiftsByDateRange` debería resolver asignaciones y plantillas con dos consultas `IN (...)` o un join, no 2N.
5. Mover `reschedule()` fuera del camino crítico de `runApp` (después del primer frame) o ejecutarlo con un debounce.
6. Añadir un test de rendimiento con umbral (p. ej., 365 días < 1 s en escritorio) y un test de que no se consulta el histórico auditado.

### Test que falta

- 3.000 turnos: `loadDashboard` bajo umbral.
- Verificar el número de consultas (contador de repositorio).
- Arranque sin esperar recordatorios.
- Muchas pendientes con paginación.

---

## S-04 · Restaurar un backup anterior a v8 deja los ajustes de notificación ausentes

**Severidad:** P1 · Alto  
**Decisión relacionada:** D-023 (backup/restore completo) y D-030 (notificaciones).

### Ubicación

- `lib/core/services/backup_service.dart:159-205` (`restoreBackup`): borra `app_settings` e inserta el contenido del backup.
- `lib/database/app_database.dart:197-213` (`_ensureNotificationSettings`): solo se ejecuta en `_onUpgrade` v8, no en restore.
- `lib/features/settings/data/repositories/settings_repository_impl.dart:176-204`: `_getBool` usa fallback, `_setBool` hace `UPDATE` de una fila que puede no existir.

### Síntoma

Un backup creado en v6/v7 no contiene las claves `notifications_enabled`, `reminder_morning_enabled` y `reminder_evening_enabled`. Al restaurarlo:

- Las claves no existen.
- `getNotificationsEnabled()` devuelve el fallback `true`.
- `setNotificationsEnabled(false)` devuelve `Right(null)` pero actualiza 0 filas.
- Al volver a leer, sigue `true`.

La UI muestra el switch apagado/apagado aparentemente, pero el valor no persiste y el scheduler no se desactiva.

### Evidencia

```text
RESTORE right=true left=
KEYS after restore=0
TOGGLE right=true before=true after=true
```

Reproducción: `tools/probes/probe_backup_settings_test.dart`.

### Impacto

- El usuario no puede desactivar recordatorios tras restaurar una copia antigua.
- La UI miente: el switch se mueve, pero el estado real no cambia.
- Los tests de backup actuales solo crean y restauran backups v8 actuales; no cubren compatibilidad.

### Recomendación

1. Tras restaurar, ejecutar `_ensureNotificationSettings` (o un `ensureDefaults` que inserte `INSERT OR IGNORE` para todas las claves nuevas).
2. Mejor aún: validar el backup contra el esquema actual y completar claves faltantes con defaults antes de confirmar.
3. `_setBool` debería usar `INSERT OR REPLACE` o comprobar `affectedRows`; si es 0, devolver `ValidationFailure`.
4. Añadir test con un backup v7 sin las tres claves.
5. Añadir un test de que un toggle devuelve `Left` si la fila no existe.

### Test que falta

- Restore de backup v7.
- Restore de backup sin `app_settings` nuevas.
- Toggle con clave ausente.

---

## S-05 · El recordatorio matutino no cubre la ventana de 7 días

**Severidad:** P1 · Alto  
**Decisión relacionada:** D-030 (“rolling 7-day schedule with stable IDs”).

### Ubicación

- `lib/features/notifications/domain/reminder_schedule.dart:52-74`: el bloque matutino crea **un solo** `ReminderRequest` para `today`.
- El bloque nocturno itera `offset = 0..days-1` (`76-113`).

### Síntoma

Con `morningEnabled = true`, `pendingAudits` no vacío y `days = 7`, se generan 1 aviso matutino (hoy) y 7 nocturnos. Si la app no se abre al día siguiente, no hay recordatorio matutino de auditorías pendientes. La promesa de “se recalcula al abrir la app o cambiar datos” no cubre los días en que la app no se abre.

### Evidencia

```text
REMINDERS total=8
mornings=[2026-12-05 08:00:00.000]
evenings=[2026-12-05 20:00, 2026-12-06 20:00, ..., 2026-12-11 20:00]
```

Reproducción: `tools/probes/probe_reminder_window_test.dart`.

### Impacto

- Se pierde el aviso de auditorías pendientes si el usuario no abre la app.
- El comportamiento no coincide con D-030 ni con el texto “Programa avisos aunque la app esté cerrada”.
- El test actual (`reminder_schedule_test.dart`) fija 3 requests y no detecta la diferencia.
- Además, el aviso nocturno se agenda a las 20:00 para **todos** los turnos de la fecha; un turno 00:00–04:00 ya terminó y el aviso llega tarde y con texto de “esta noche”. La frontera temporal del recordatorio también es solo por fecha.

### Recomendación

1. Programar un aviso matutino por cada día de la ventana (7), con el conteo actual de pendientes o un texto genérico.
2. O usar una notificación diaria repetida del sistema, si el plugin lo permite, y mantener IDs estables.
3. Reprogramar al abrir/cambiar datos para actualizar el conteo.
4. Añadir test: 7 días → 7 matutinos + 7 nocturnos.
5. Actualizar el test existente que espera 3.

### Test que falta

- Ventana de 7 días con ambos avisos.
- App cerrada varios días.
- Cambio de conteo de pendientes.

---

## S-06 · Baja de vecino y excepciones no reprograman recordatorios ni refrescan turnos

**Severidad:** P1 · Alto  
**Decisión relacionada:** D-030 (“rescheduled on launch, settings changes and data changes”), D-028/D-029.

### Ubicación

- `lib/features/neighbors/presentation/cubit/neighbors_cubit.dart:91-99`: `setActive` solo recarga vecinos.
- `lib/features/shifts/presentation/pages/schedule_exceptions_page.dart:280-291` y `333-343`: crea/borra excepción y solo recarga la propia página.
- `lib/features/settings/presentation/pages/settings_page.dart:729-737`: sí llama `ReminderCoordinator.reschedule()` tras seed/restore.
- `lib/features/shifts/presentation/cubit/shifts_cubit.dart:382-390`: sí reprograma tras cambios de turno.

### Síntoma

- Dar de baja a un vecino quita sus asignaciones futuras, pero el recordatorio nocturno ya programado puede seguir incluyendo su nombre.
- Crear una excepción que borra turnos no cancela los recordatorios de esos turnos.
- La lista de turnos (`ShiftsCubit`) y el calendario no se refrescan tras la baja o la excepción; al volver a Home pueden mostrar datos borrados.
- El dashboard se actualiza si el usuario pulsa refrescar, pero no automáticamente.

### Impacto

- Avisos con personas o turnos que ya no existen.
- UI que muestra guardias eliminadas.
- El operador puede creer que la excepción no se aplicó.

### Recomendación

1. Centralizar un evento de “datos cambiaron” que dispare:
   - `ShiftsCubit.loadDashboard()` y `loadRange` si hay rango activo;
   - `ReminderCoordinator.reschedule()`.
2. Llamarlo desde `NeighborsCubit.setActive`, `ScheduleExceptionsPage` (crear/borrar) y `SettingsPage` (seed/restore).
3. Mientras exista un rango de calendario cargado, refrescarlo; o invalidar el estado para que la próxima visita recargue.
4. Test de que tras baja/excepción, el coordinador recibe `scheduleAll` con los turnos actuales.

### Test que falta

- Baja de vecino con recordatorio programado.
- Excepción que borra un turno con recordatorio.
- Refresco de Home/Calendario tras excepción.
- Refresco tras restore/seed (el rango del calendario).

---

## Resumen P1

| ID | Fix mínimo |
|---|---|
| S-02 | `shiftId` nullable + test de historial tras borrado. |
| S-03 | Consulta de pendientes + batch + no bloquear arranque. |
| S-04 | `ensureDefaults` tras restore + `_setBool` con filas afectadas. |
| S-05 | 7 avisos matutinos o repetición diaria. |
| S-06 | Reschedule/refresh centralizado tras baja y excepción. |
