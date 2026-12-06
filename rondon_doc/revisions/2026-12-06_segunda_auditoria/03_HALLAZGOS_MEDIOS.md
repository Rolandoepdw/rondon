# Hallazgos medios (P2)

---

## S-07 · El historial se corta en 500 filas sin paginación ni aviso

**Ubicación:** `shift_repository_impl.dart:819-844` (`LIMIT 500`), `change_log_page.dart:183-193` (muestra `${_entries.length} movimientos`).

**Síntoma:** con más de 500 cambios, la pantalla muestra 500 y dice “500 movimientos” como si fuera el total. No hay “hay más”, paginación ni orden por cursor.

**Impacto:** el operador no puede auditar el historial completo; cree que no hay más.

**Fix:** devolver total + página, `LIMIT/OFFSET` con filtros, o cursor por `created_at/rowid`; indicar “mostrando 500 de N”.

**Test:** insertar 600 logs y verificar total/página.

---

## S-08 · La foto de plantilla pierde `display_order`

**Ubicación:** `_templateForShift` (`shift_repository_impl.dart:1589-1618`) devuelve `displayOrder: 0` siempre. `calendar_page.dart:379-388` ordena por `template.displayOrder`.

**Síntoma:** todos los turnos históricos tienen orden 0; el orden de las plantillas en el calendario es el orden de la consulta/rowid, no el definido por el operador.

**Impacto:** orden no determinista y distinto del configurado.

**Fix:** guardar `display_order` en la foto del turno (columna v6/v8) o resolverlo desde la plantilla viva para turnos actuales y usar un desempate estable por nombre/id.

**Test:** dos plantillas con orden 1/2, leer turnos y verificar el orden.

---

## S-09 · La migración v2→v3 sigue borrando asignaciones de turnos duplicados

**Ubicación:** `app_database.dart:128-143`. Conserva `MIN(rowid)` por `(date, template)` y borra el resto; `shift_assignments` tiene `ON DELETE CASCADE`.

**Síntoma:** si una base v2 tiene duplicados, las asignaciones de los turnos descartados se eliminan. No se consolidan en el turno conservado; no se elige el “mejor” (con asistencia/ledger).

**Impacto:** pérdida silenciosa de asistencia en un upgrade antiguo. No hay test de v2.

**Fix:** migración que consolide asignaciones y ledger en el turno conservado o que aborte con un mensaje si hay duplicados con historial; test con v2 real.

---

## S-10 · El test de ruta de escritorio puede tocar el `APPDATA` real y copiar el legado

**Ubicación:** `test/database/app_database_path_test.dart:6-12` llama `AppDatabase.resolveDefaultDatabasePath()` sin inyectar un `APPDATA` temporal. `app_database.dart:57-104` crea `%APPDATA%/Rondon` y `_migrateLegacyDesktopDatabase` copia `.dart_tool/.../rondon.db` si el destino no existe.

**Síntoma:** en una máquina de desarrollo/CI, el test puede crear el directorio real y copiar una base de test/legado a la carpeta de producción. No limpia nada. Además, `_migrateLegacyDesktopDatabase` atrapa cualquier error de copia y continúa: si la copia falla, la app abre una base nueva vacía y el legado queda huérfano.

**Impacto:** contaminación de datos del usuario; test no hermético.

**Fix:** permitir override de la base/entorno (o extraer `resolveDesktopPath(base)` puro) y usar un directorio temporal; test sin side effects.

---

## S-11 · Excepciones sin restricción global vs. por plantilla ni índice único

**Ubicación:** `app_database.dart:521-535` (sin `UNIQUE(date, shift_template_id)`), `schedule_exception_repository_impl.dart:155-170` (duplicado solo por mismo alcance).

**Síntoma:** se puede crear una excepción global y otra por plantilla para la misma fecha; no hay error ni aviso. Dos inserts concurrentes pueden duplicar (la comprobación es consulta + insert, sin constraint).

**Impacto:** reglas ambiguas, duplicados, limpiezas repetidas.

**Fix:** índice único con `COALESCE(shift_template_id,'*')` o dos columnas normalizadas; validar que no exista una global al crear una específica y viceversa; test.

---

## S-12 · Restaurar desde Drive/archivo no crea una copia local previa

**Ubicación:** `settings_page.dart:419-453` (archivo), `520-556` (Drive); `BackupService.restoreBackup` reemplaza todo.

**Síntoma:** la UI advierte que se reemplazarán los datos, pero no ofrece ni crea automáticamente un backup del estado actual antes de restaurar. Un archivo equivocado o una copia remota vieja no tiene vuelta atrás inmediata.

**Impacto:** pérdida de datos por restore accidental.

**Fix:** crear un backup local `pre-restore` antes de aplicar y mostrar su nombre; o exigir confirmación adicional con checkbox.

---

## S-13 · `deleteShift` puede borrar un turno con asistencia decidida sin ledger

**Ubicación:** `shift_repository_impl.dart:721-773` solo bloquea `AUDITADO` y `ledger`. No mira `attendance_status`.

**Síntoma:** un turno no auditado con una asignación `PRESENTE`/`FALTA` pero sin ledger (datos legacy, importados o seed) se puede borrar y pierde la decisión.

**Impacto:** asistencia histórica destruida sin asiento contable.

**Fix:** bloquear si cualquier asignación tiene `attendance_status != PENDIENTE`; o exigir auditoría/reopen.

---

## S-14 · `setNeighborActive` puede quitar asignaciones de un turno auditado con `PENDIENTE` legacy

**Ubicación:** `neighbor_repository_impl.dart:102-147`; filtra por `s.date >= today` y `attendance_status`, pero no por `s.status != AUDITADO`.

**Síntoma:** si una base antigua/parcial tiene un turno `AUDITADO` con una asignación `PENDIENTE`, la baja la elimina y deja el turno auditado incompleto.

**Impacto:** corrupción de una auditoría cerrada.

**Fix:** bloquear cualquier turno `AUDITADO`, aunque la asignación esté pendiente; test con auditoría parcial legacy.

---

## S-15 · `generateShiftsRange` no tiene guardia de concurrencia

**Ubicación:** `shifts_cubit.dart:221-247`; no hay `_generateRequest` ni `if (state.rangeLoading) return`.

**Síntoma:** doble clic en “Planificar” lanza dos generaciones. Una puede fallar por el índice único `(date, template)` y mostrar un error confuso; ambas pueden reprogramar recordatorios.

**Impacto:** errores intermitentes y trabajo duplicado.

**Fix:** token/boolean de generación, deshabilitar el botón con `rangeLoading`, y deduplicar por rango.

---

## S-16 · Seed/restore/clear no refrescan el rango del calendario

**Ubicación:** `settings_page.dart:729-737` llama `loadDashboard()` pero no `loadRange`; el calendario conserva `rangeShifts` viejos.

**Síntoma:** tras cargar un escenario, restaurar un backup o vaciar la base, Home se actualiza pero el calendario sigue mostrando el estado anterior hasta cambiar de mes o refrescar.

**Impacto:** datos obsoletos en una vista primaria.

**Fix:** invalidar el rango (`rangeStart/rangeEnd`) o llamar `loadRange` si existe; test de restore + calendario.

---

## Resumen P2

| ID | Tema |
|---|---|
| S-07 | Límite 500 sin paginación. |
| S-08 | `display_order` 0 en snapshot. |
| S-09 | v2→v3 pierde asignaciones. |
| S-10 | Test de ruta toca APPDATA real. |
| S-11 | Excepciones duplicadas/global vs. plantilla. |
| S-12 | Sin backup pre-restore. |
| S-13 | Borrar turno con asistencia sin ledger. |
| S-14 | Baja toca auditoría parcial legacy. |
| S-15 | Generación concurrente. |
| S-16 | Calendario no se refresca tras seed/restore. |
