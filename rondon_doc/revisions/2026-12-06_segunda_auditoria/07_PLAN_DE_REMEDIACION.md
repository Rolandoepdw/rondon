# Plan de remediación · segunda auditoría

El orden prioriza **no perder asistencia** y **no romper el historial** antes de optimizar.

## Fase 0 · Contención (1–2 días)

### 1. S-01 · Frontera temporal única

**Cambio**
- Crear un helper puro:
  ```dart
  bool planningLocked(ScheduledShiftEntity shift, DateTime now) =>
      shift.hasEnded(now);
  ```
- Usarlo en:
  - `ShiftRepositoryImpl.executeSubstitution`
  - `ShiftRepositoryImpl._evaluateAssignmentChange`
  - `ShiftRepositoryImpl.deleteShift`
  - `NeighborRepositoryImpl.setNeighborActive`
  - `ScheduleExceptionRepositoryImpl._preview`
  - UI `canAdjust` en Home y Calendario
- Excepciones: `firstDate = DateTime.now() + 1 día`; rechazar fechas pasadas/en curso.
- Baja: retirar solo `shift.startsAt > now`; bloquear si hay turno terminado/en curso sin auditar.
- Borrado: solo turnos futuros.

**Aceptación**
- Con reloj fijo a las 10:00, un turno de hoy 00:00–04:00 no se puede editar, sustituir, borrar ni retirar por baja.
- Una excepción de ayer/hoy en curso se rechaza.
- Una excepción de mañana sigue funcionando.
- Tests de los cuatro repos + UI.

### 2. S-02 · Historial con `shift_id` nulo

**Cambio**
- `ScheduleChangeLogEntry.shiftId` → `String?`.
- `fromMap` → `as String?`.
- `getChangeLog` no debe fallar por filas con `shift_id` nulo.
- Filtro por turno: usar snapshot (`shift_date` + template) o un ID estable.

**Aceptación**
- Crear, asignar, borrar, abrir historial: se ve `DELETE_SHIFT`.
- `getChangeLog()` devuelve `Right` con logs nulos.
- `ChangeLogPage` renderiza.

## Fase 1 · Producto y confiabilidad (3–5 días)

### 3. S-03 · Carga de pendientes sin todo el histórico

- Añadir `getPendingAudits({limit, offset})` al repositorio:
  ```sql
  SELECT s.* FROM scheduled_shifts s
  WHERE s.date < :today AND s.status != 'AUDITADO'
  ORDER BY s.date DESC LIMIT :limit OFFSET :offset
  ```
- Devolver total para paginación.
- Dashboard: cargar hoy + conteo/primera página; “Ver todas” bajo demanda.
- ReminderCoordinator: usar conteo, no lista completa.
- Batch de asignaciones/plantilla con `IN`/join.
- Mover `reschedule` después de `runApp`.

**Aceptación**
- 3.000 turnos: dashboard < 1 s en escritorio.
- No se consultan auditorías cerradas.
- Arranque no bloquea por recordatorios.

### 4. S-04 · Defaults tras restore

- `BackupService.restoreBackup` llama `ensureSettingsDefaults(txn)` con `INSERT OR IGNORE` para claves v8.
- `_setBool` comprueba `affectedRows`; si 0, `Left`.
- Test con backup v7.

### 5. S-05 · 7 avisos matutinos

- Iterar `offset = 0..days-1` también para el matutino.
- Mantener IDs estables.
- Test 7+7.

### 6. S-06 · Reschedule/refresh centralizado

- Evento `DataChanged` o llamada explícita desde:
  - `NeighborsCubit.setActive`
  - `ScheduleExceptionsPage` create/delete
  - `SettingsPage` seed/restore/clear
- Refrescar dashboard, rango visible y recordatorios.
- Test con fakes.

## Fase 2 · Integridad y UX (3–4 días)

### 7. S-07 · Paginación del historial
- `getChangeLog` con `limit/offset` y total.
- UI “Mostrando X de Y”.

### 8. S-08 · Snapshot `display_order`
- Añadir columna a `scheduled_shifts` (v9) y backfill.
- `_templateForShift` la usa.
- Test de orden.

### 9. S-09 · Migración v2→v3
- Consolidar asignaciones/ledger en el turno conservado o abortar con error si hay historial.
- Test v2 con duplicados.

### 10. S-10 · Test de ruta aislado
- Extraer `resolveDesktopPath(base)` puro o permitir override de `APPDATA`.
- Test con temp; no copiar legado real.

### 11. S-11 · Excepciones
- Índice único normalizado.
- Validar global vs. específica.
- Tests.

### 12. S-12 · Backup pre-restore
- Crear backup `pre-restore` antes de cualquier restore de archivo/Drive.
- Mostrar nombre y permitir deshacer.

### 13. S-13/S-14 · Borrado/baja seguros
- `deleteShift` bloquea si `attendance_status != PENDIENTE`.
- `setNeighborActive` bloquea turnos `AUDITADO` con `PENDIENTE` legacy.
- Tests.

### 14. S-15 · Generación concurrente
- Token/boolean; deshabilitar botón.
- Test doble llamada.

### 15. S-16 · Refresco de calendario
- `_refreshAllCubits` llama `loadRange` si hay rango.
- Test restore + calendario.

## Fase 3 · Pulido (1–2 días)

- S-17: filtro por turno borrado.
- S-18: fixtures v1-v7.
- S-19: comentario `dart_test.yaml`.
- S-20: copy de excepción.
- S-21: WhatsApp E.164.
- S-22: errores de dominio y PII.

## Orden de PRs sugerido

| PR | Contenido | Riesgo |
|---|---|---|
| 1 | Helper temporal + S-01 en repos | Medio; toca cuatro caminos. |
| 2 | S-02 nullable + test de historial | Bajo. |
| 3 | S-04 defaults restore + `_setBool` | Bajo. |
| 4 | S-05 7 matutinos | Bajo. |
| 5 | S-06 reschedule centralizado | Bajo. |
| 6 | S-03 pendientes/batch/arranque | Medio. |
| 7 | S-07/S-08 paginación/orden | Bajo. |
| 8 | S-09 migración v2 | Alto. |
| 9 | S-10/S-11/S-12 | Bajo. |
| 10 | S-13/S-14/S-15/S-16 | Bajo. |
| 11 | P3 | Bajo. |

## Métricas de salida

- 0 hallazgos P0/P1 abiertos.
- Tests de regresión para S-01, S-02, S-04, S-05, S-06.
- `flutter analyze` 0.
- Suite base > 90 tests, verde.
- Invariantes de semillas 0.
- 3.000 turnos: dashboard < 1 s.
- Historial funciona después de borrar.
- Un turno terminado no se puede modificar hasta auditar.
- Un backup v7 restaurado conserva los switches de notificación.

## Qué **no** hacer

- No “arreglar” S-01 solo en la UI; el repositorio es la frontera.
- No añadir otro flag de fecha; usar `hasEnded(now)`.
- No paginar el historial en memoria después de traer 10.000 filas; hacerlo en SQL.
- No confiar en `allow_under_quota` ni en `status` para la frontera temporal.
- No restaurar backups antiguos sin completar defaults.
