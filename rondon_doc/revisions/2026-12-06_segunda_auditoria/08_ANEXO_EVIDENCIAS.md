# Anexo de evidencias · segunda auditoría

## Entorno y alcance

- Windows, Flutter/Dart del proyecto.
- Commits revisados: `27790a8` → `1fe895f`.
- `lib/` sin cambios durante esta revisión.
- Se leyó `rondon_doc/agent/08_DECISIONS.md` por indicación del usuario; no se usó el resto de documentación como fuente de verdad.
- Las sondas usan `AppDatabase.databasePathOverride` + `Directory.systemTemp`; no tocan la base real.

## Comandos

```powershell
flutter analyze --no-pub
# No issues found!

flutter test --no-pub
# 79/79 tests passed

flutter test --no-pub rondon_doc/revisions/2026-12-06_segunda_auditoria/tools/probes
# 16/16 tests passed (sondas de diagnóstico)
```

Script reproducible:

```powershell
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-06_segunda_auditoria\tools\run_audit.ps1
```

## Evidencia S-01 · frontera temporal

### Excepción sobre un turno pasado

```text
PREVIEW past.canApply=true past.safe=1
PREVIEW future.canApply=true future.safe=1
CREATE past right=true value=1
REMAINING shifts=[future-shift]
DELETE-LOG rows=1 dates=[2026-11-26]
```

Archivo: `tools/probes/probe_exception_past_test.dart`.

### Turno de hoy ya terminado

Reloj fijo `2026-11-15 10:00`; turno `2026-11-15 00:00–04:00`.

```text
DEACT count=1
DEACT right=true
DEACT remaining=[]
DEACT active=0

ENDED-REMOVE right=true applied=true codes=[]
ENDED-REMOVE remaining=[]

ENDED-SUB right=true left=
ENDED-SUB remaining=[n1, n2]

ENDED-DELETE right=true left=
ENDED-DELETE remaining=0
```

Archivo: `tools/probes/probe_ended_today_test.dart`.

### Código relevante

- `lib/features/shifts/data/repositories/shift_repository_impl.dart:133-140` · sustitución bloquea solo por fecha.
- `...:878-889` · evaluación bloquea solo por fecha.
- `...:721-773` · borrado sin `hasEnded`.
- `lib/features/neighbors/data/repositories/neighbor_repository_impl.dart:102-147` · baja con `s.date >= today`.
- `lib/features/shifts/data/repositories/schedule_exception_repository_impl.dart:172-219` · preview sin fecha.
- `lib/features/shifts/presentation/pages/schedule_exceptions_page.dart:179-197` · date picker desde 2000.
- `lib/features/shifts/presentation/pages/home_page.dart:436` · `canAdjust`.
- `lib/features/shifts/presentation/pages/calendar_page.dart:347-353` · `onAdjust`.
- `lib/features/shifts/domain/entities/scheduled_shift.dart:167-208` · `startsAt`, `endsAt`, `hasEnded`, `isOngoing` (ya existen y no se usan en esos caminos).

## Evidencia S-02 · historial con `shift_id` nulo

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

Archivo: `tools/probes/probe_change_log_null_test.dart`.

Código:

- `schedule_change_log.shift_id` nullable: `app_database.dart:489-519`.
- FK `ON DELETE SET NULL`: `app_database.dart:507`.
- Cast: `schedule_change_log_entry.dart:63-80`.
- `getChangeLog`: `shift_repository_impl.dart:819-844`.
- `deleteShift` / `createExceptionWithCleanup` escriben y borran: `shift_repository_impl.dart:721-773`, `schedule_exception_repository_impl.dart:106-120`.

## Evidencia S-03 · rendimiento

```text
PERF shifts=300 elapsedMs=188
```

Archivo: `tools/probes/probe_performance_test.dart` (300 turnos, 3 plantillas).

Código:

- `shifts_cubit.dart:139-145` · `historyStart = DateTime(2000)`.
- `reminder_coordinator.dart:54-66` · histórico desde 2000.
- `shift_repository_impl.dart:38-59` · 1 consulta de asignaciones + 1 de plantilla por turno.
- `main.dart:44-48` · `await reschedule()` antes de `runApp`.

## Evidencia S-04 · backup v7

```text
RESTORE right=true left=
KEYS after restore=0
TOGGLE right=true before=true after=true
```

Archivo: `tools/probes/probe_backup_settings_test.dart`.

Código:

- `backup_service.dart:159-205` · restore reemplaza `app_settings`.
- `app_database.dart:197-213` · defaults solo en upgrade v8.
- `settings_repository_impl.dart:176-204` · `_setBool` no comprueba filas.

## Evidencia S-05 · ventana de recordatorios

```text
REMINDERS total=8
mornings=[2026-12-05 08:00:00.000]
evenings=[2026-12-05 20:00, 2026-12-06 20:00, 2026-12-07 20:00,
          2026-12-08 20:00, 2026-12-09 20:00, 2026-12-10 20:00,
          2026-12-11 20:00]
```

Archivo: `tools/probes/probe_reminder_window_test.dart`.

Código:

- `reminder_schedule.dart:52-74` · matutino solo `today`.
- `reminder_schedule.dart:76-113` · nocturno itera `days`.

## Evidencia de invariantes por semilla

```text
demoFull: {balance_vs_ledger: 0, audited_with_pending: 0,
  same_day_double_booking: 0, over_quota: 0, status_vs_coverage: 0,
  snapshot_incomplete: 0, notification_settings_missing: 0,
  min_days_invalid: 0, exception_duplicates: 0, exception_leaves_shift: 0}
edgeRest: ...
edgeGender: ...
edgeDeficit: ...
edgeAudit: ...
empty: ...
```

Todas las semillas dan 0 en los invariantes. Esto confirma que la coherencia status/cobertura de la primera auditoría quedó corregida.

Archivo: `tools/probes/invariant_audit_test.dart`.
SQL: `tools/sql/invariant_checks.sql`.

## Lista de sondas

| Sonda | Hallazgo |
|---|---|
| `probe_change_log_null_test.dart` | S-02, S-17 |
| `probe_ended_today_test.dart` | S-01 |
| `probe_exception_past_test.dart` | S-01 |
| `probe_backup_settings_test.dart` | S-04 |
| `probe_reminder_window_test.dart` | S-05 |
| `probe_performance_test.dart` | S-03 |
| `invariant_audit_test.dart` | Coherencia de semillas |

## Diferencias con la primera auditoría

- La base de tests pasó de 39 a 79; usa `databasePathOverride` temporal.
- Se añadieron snapshot, reopen, change log, excepciones, backup, Drive, notificaciones y `EN_CURSO`.
- Los P0 originales tienen tests de regresión.
- La deuda restante se concentra en la frontera temporal, el historial tras borrado, la ventana de recordatorios, el rendimiento y la compatibilidad de backups.

## Estado del repo

- Sin cambios en `lib/`.
- Solo se añadió `rondon_doc/revisions/2026-12-06_segunda_auditoria/`.
- `flutter analyze` limpio.
- No se borró ni modificó la base real.
