# Anexo de evidencias

## Entorno

- Fecha: 2026-12-12.
- Commit base: `35def4a`.
- Rama: `master`.
- Estado inicial: árbol limpio salvo `rondon_doc/revisions/2026-12-12_tercera_auditoria/`.
- Flutter/Dart: el usado por el proyecto; `flutter analyze --no-pub` limpio.

## Comandos ejecutados

```powershell
flutter analyze --no-pub
flutter test --no-pub
flutter test --no-pub rondon_doc/revisions/2026-12-12_tercera_auditoria/tools/probes
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-12_tercera_auditoria\tools\run_audit.ps1
```

## Resultado del runner

```text
===== flutter analyze =====
Analyzing rondon...
No issues found! (ran in 19.5s)

===== Suite base =====
00:51 +91: All tests passed!

===== Sondas de la tercera auditoria =====
00:11 +7: All tests passed!

===== Resumen =====
Todo paso.
Log: C:\Rolando\AProjects\rondon\rondon_doc\revisions\2026-12-12_tercera_auditoria\tools\last_run.log
```

## T-01 · v2 con dos vecinos

Archivo: `tools/probes/probe_v2_migration_audit_test.dart`.

```text
V2 shifts=[{id: keep, date: 2026-11-20, shift_template_id: tpl-1,
  status: AUDITADO, ... template_name: Turno, start_time: 20:00,
  end_time: 00:00, target_quota: 2, min_active_profiles: 1,
  allowed_gender: MIXED, display_order: 1}]
V2 assignments=[
  {id: a1, scheduled_shift_id: keep, neighbor_id: n1,
   attendance_status: PENDIENTE, balance_impacted: 0},
  {id: a2, scheduled_shift_id: keep, neighbor_id: n2,
   attendance_status: PRESENTE, balance_impacted: 0}
]
V2 audited_with_pending=[{id: keep, date: 2026-11-20,
  neighbor_id: n1, attendance_status: PENDIENTE}]
```

## T-01 · v2 con el mismo vecino

Archivo: `tools/probes/probe_v2_same_neighbor_test.dart`.

```text
SAME shifts=[{id: keep, ... status: AUDITADO ...}]
SAME assignments=[{id: a-keep, scheduled_shift_id: keep, neighbor_id: n1,
  attendance_status: PENDIENTE, balance_impacted: 0}]
SAME ledger=[{neighbor_id: n1, scheduled_shift_id: keep, delta: 1}]
SAME audited_with_pending=[{id: keep, neighbor_id: n1,
  attendance_status: PENDIENTE, balance_impacted: 0}]
```

Interpretación: la asignación `PRESENTE` del duplicado desaparece; el ledger +1 se mueve al keeper, que sigue `PENDIENTE`. El turno queda cerrado pero incompleto.

## T-02 · recordatorio nocturno

Archivo: `tools/probes/probe_reminder_evening_test.dart`.

```text
EVENING ended_morning=[202612122:2026-12-12 20:00:00.000:
  Hay guardia planificada, pero aún no tiene asignaciones.]
EVENING audited_only=[202612122:2026-12-12 20:00:00.000:
  Hay guardia planificada, pero aún no tiene asignaciones.]
EVENING overnight=[202612122:2026-12-12 20:00:00.000:
  Hay guardia planificada, pero aún no tiene asignaciones.]
```

Los tres escenarios producen el mismo request. El primero terminó a las 04:00; el segundo ya está auditado. Solo el tercero es una guardia nocturna vigente.

## T-03/T-04 · pendientes > 200

Archivo: `tools/probes/probe_pending_limit_test.dart`.

```text
PENDING total=260 returned=200 first=2025-09-17 last=2025-03-02
PENDING nextOffset returned=60 first=2025-03-01 last=2025-01-01
```

La UI (`home_page.dart:350`) pide `limit: 200` sin offset; las 60 filas de la segunda página existen pero no se muestran.

## T-05 · `addException` en el pasado

Archivo: `tools/probes/probe_exception_past_test.dart`.

```text
PAST preview.canApply=false
  reason=Las excepciones solo se pueden crear para fechas futuras.
  Para una fecha pasada o de hoy, audita o corrige los turnos.
PAST addException right=true value=RIGHT
PAST createExceptionWithCleanup right=false
  value=LEFT:Las excepciones solo se pueden crear para fechas futuras...
PAST exceptions=[{date: 2026-12-02, reason: Alta directa en el pasado}]
PAST shifts=[{id: past-a, date: 2026-12-02},
             {id: past-b, date: 2026-12-03}]
PAST bypassed=true cleanupBlocked=true
```

## T-06 · excepciones solapadas v8 → v9

Archivo: `tools/probes/probe_exception_overlap_test.dart`.

```text
OVERLAP version=9 rows=[
  {id: global, date: 2027-01-10, shift_template_id: null},
  {id: specific, date: 2027-01-10, shift_template_id: tpl-1}
]
OVERLAP index=[{name: idx_exceptions_unique,
  sql: CREATE UNIQUE INDEX idx_exceptions_unique
       ON schedule_exceptions(date, COALESCE(shift_template_id, '*'))}]
```

## T-07 · metadato de backup / control negativo

Archivo: `tools/probes/probe_backup_collision_test.dart`.

```text
COLLISION before=...\backups\rondon-backup-20261212-145635-000225.json
  name=Original dbVersion=9 payloadSchema=8
COLLISION restoreRight=true
COLLISION files=2 pathExists=true afterName=Original
```

Interpretación:

- El backup de seguridad se crea con otro nombre; no sobrescribe el archivo restaurado (control negativo, sin hallazgo).
- El payload declara `schemaVersion: 8` mientras `dbVersion=9` (T-07).

## Referencias de código

| Ubicación | Qué muestra |
|---|---|
| `lib/database/app_database.dart:215-275` | Consolidación v2 y marca `AUDITADO`. |
| `lib/database/app_database.dart:237-253` | Borra asignaciones que colisionan por vecino. |
| `lib/database/app_database.dart:311-322` | Dedupe v9 solo por mismo alcance. |
| `lib/database/app_database.dart:662-666` | Índice único que permite global + plantilla. |
| `lib/features/notifications/domain/reminder_schedule.dart:79-115` | Bloque nocturno. |
| `lib/features/notifications/domain/reminder_schedule.dart:91-94` | Filtro solo por fecha. |
| `lib/features/shifts/data/repositories/shift_repository_impl.dart:79-104` | Pendientes: SQL amplio, filtro Dart, `skip/take`. |
| `lib/features/shifts/data/repositories/shift_repository_impl.dart:493-494` | Auditoría ya cerrada devuelve `Right`. |
| `lib/features/shifts/presentation/pages/home_page.dart:350` | `loadPendingAudits(limit: 200)`. |
| `lib/features/shifts/presentation/pages/home_page.dart:382-385` | Lista sin paginación. |
| `lib/features/shifts/data/repositories/schedule_exception_repository_impl.dart:44-64` | `addException` sin validación de fecha. |
| `lib/features/shifts/data/repositories/schedule_exception_repository_impl.dart:183-194` | Validación futura dentro de `_preview`. |
| `lib/core/services/backup_service.dart:30` | `schemaVersion = 8`. |

## Inventario de sondas

| Archivo | Tipo | Hallazgo |
|---|---|---|
| `probe_v2_migration_audit_test.dart` | diagnóstico | T-01 |
| `probe_v2_same_neighbor_test.dart` | diagnóstico | T-01 |
| `probe_reminder_evening_test.dart` | diagnóstico | T-02 |
| `probe_pending_limit_test.dart` | diagnóstico | T-03/T-04 |
| `probe_exception_past_test.dart` | diagnóstico | T-05 |
| `probe_exception_overlap_test.dart` | diagnóstico | T-06 |
| `probe_backup_collision_test.dart` | diagnóstico + control | T-07 / sin hallazgo |

Todas usan `_audit_support.dart`, que crea `%TEMP%/rondon_audit2_*`, asigna `AppDatabase.databasePathOverride` y cierra/borra al terminar.

## Limitaciones

- Las sondas no simulan notificaciones visuales reales; prueban el request del scheduler.
- La migración v2 se prueba con un esquema mínimo, no con una base real de producción.
- No se probó una base v8 real completa con excepciones solapadas; se simuló el estado y se ejecutó la migración v9.
- No se midió T-04 con 10,000 turnos; la evidencia es estructural (código + recorrido lineal).
- Los hallazgos T-05 y T-06 no son alcanzables desde la UI actual; se reportan como deuda de contrato/migración.
