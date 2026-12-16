# Anexo de evidencias

## Entorno

- Fecha: 2026-12-16.
- Commit base: `e9e53a6` (`fix: close third-audit data and reminder defects`).
- Commit anterior: `2639035` (tercera auditoría).
- Rama: `master`; árbol limpio salvo esta carpeta.
- Base auditada: 30 archivos de test, 103 tests.

## Comandos ejecutados

```powershell
flutter analyze --no-pub
flutter test --no-pub
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-16_cuarta_auditoria\tools\run_audit.ps1
flutter test --no-pub rondon_doc/revisions/2026-12-12_tercera_auditoria/tools/probes
```

## Resultado del runner final

```text
===== flutter analyze =====
Analyzing rondon...
No issues found! (ran in 28.4s)

===== Suite base =====
01:29 +103: All tests passed!

===== Sondas de la cuarta auditoria =====
00:19 +7: All tests passed!

===== Resumen =====
Todo paso.
Log: C:\Rolando\AProjects\rondon\rondon_doc\revisions\2026-12-16_cuarta_auditoria\tools\last_run.log
```

## T4-01 · triggers e índices en migración v2→v9

Archivo: `tools/probes/probe_legacy_triggers_test.dart`.

```text
LEGACY-BEFORE triggers=[trg_ledger_au]
LEGACY-BEFORE indexes=[idx_ledger_neighbor, idx_ledger_shift,
  idx_shifts_date_template, sqlite_autoindex_*]
LEGACY-BEFORE ledgerRows=0 net=0 balance=0
LEGACY auditRight=true
LEGACY-AFTER triggers=[trg_ledger_au]
LEGACY-AFTER indexes=[idx_ledger_neighbor, idx_ledger_shift,
  idx_shifts_date_template, sqlite_autoindex_*]
LEGACY-AFTER ledgerRows=1 net=-1 balance=0
```

Control con base v9 nueva:

```text
FRESH-BEFORE triggers=[trg_ledger_ad, trg_ledger_ai, trg_ledger_au]
FRESH-BEFORE indexes=[idx_assignments_neighbor,
  idx_assignments_neighbor_shift, idx_assignments_shift,
  idx_ledger_neighbor, idx_ledger_shift, idx_neighbors_active,
  idx_neighbors_balance, idx_shifts_date, idx_shifts_date_template,
  sqlite_autoindex_*]
FRESH-BEFORE ledgerRows=0 net=0 balance=0
FRESH auditRight=true
FRESH-AFTER triggers=[trg_ledger_ad, trg_ledger_ai, trg_ledger_au]
FRESH-AFTER ledgerRows=1 net=-1 balance=-1
```

Interpretación: el ledger registra `-1`; en la base migrada el balance no se mueve porque falta `trg_ledger_ai`. El bloque `oldVersion < 5` (`app_database.dart:154-173`) solo crea `trg_ledger_au` y dos índices del ledger; `_createDB` (`652-705`) crea los tres triggers y nueve índices.

## T4-02 · restore de backup v8 con excepciones

Archivo: `tools/probes/probe_restore_v8_exceptions_test.dart`.

```text
RESTORE-OVERLAP right=true rows=[
  {id: global, date: 2027-01-10, shift_template_id: null},
  {id: specific, date: 2027-01-10, shift_template_id: tpl-1}
]
```

```text
RESTORE-DUP right=false
message=No se pudo restaurar la copia: SqfliteFfiException(sqlite_error: 2067,
  SqliteException(2067): while executing statement,
  UNIQUE constraint failed: index 'idx_exceptions_unique', constraint failed
  (code 2067) Causing statement: INSERT INTO schedule_exceptions ...
  parameters: dup-b, 2027-01-10, tpl-1, Duplicate legacy B ...)
rows=0
```

Interpretación: `restoreBackup` inserta las excepciones tal cual (`backup_service.dart:195-203`). El índice único v9 rechaza duplicados exactos; no hay limpieza de solapamientos fuera de `_migrateV9` (`app_database.dart:399-421`).

## T4-03 · metadatos de sustitución en consolidación v2

Archivo: `tools/probes/probe_v2_substitute_metadata_test.dart`.

```text
SUBMETA after-migration=[
  {id: a-keep, scheduled_shift_id: keep, neighbor_id: n1,
   is_substitute: 0, substitute_for_neighbor_id: null,
   attendance_status: PRESENTE, effective_operational_profile: ACTIVE,
   balance_impacted: 1, created_at: null}
]
SUBMETA reopenRight=true auditRight=true
net=0 expectedNet=1 rewardLost=true balance=1
SUBMETA final=[
  {id: a-keep, scheduled_shift_id: keep, neighbor_id: n1,
   is_substitute: 0, substitute_for_neighbor_id: null,
   attendance_status: PRESENTE, effective_operational_profile: ACTIVE,
   balance_impacted: 1, created_at: null}
]
```

Interpretación: la decisión `PRESENTE` del duplicado se copió, pero se perdieron `is_substitute=1`, `substitute_for_neighbor_id='n2'` y `effective_operational_profile='SUPPORT'`. Tras reabrir y re-auditar como presente, el ledger neto queda 0 en vez de +1 porque la recompensa depende de `is_substitute`. El balance impreso (1) queda desincronizado además por T4-01.

## T4-04 · ledger duplicado del mismo vecino

Archivo: `tools/probes/probe_v2_ledger_double_test.dart`.

```text
DOUBLE assignments=1 ledgerRows=2 net=2 balance=2
DOUBLE ledger=[
  {neighbor_id: n1, scheduled_shift_id: keep, delta: 1,
   reason: COBERTURA_VOLUNTARIA},
  {neighbor_id: n1, scheduled_shift_id: keep, delta: 1,
   reason: COBERTURA_VOLUNTARIA}
]
```

Interpretación: había dos turnos duplicados auditados con `n1` `PRESENTE` y un ledger `+1` en cada uno. La consolidación deja una sola asignación, mueve ambos ledger y conserva el balance `2`.

## T4-05 · carrera de paginación de pendientes

Archivo: `tools/probes/probe_pending_race_test.dart`.

```text
RACE initial=100 total=120
RACE after-dashboard=7 total=120
RACE final=27 total=120 missing=93 missingSample=[s-20, s-21, s-22, s-23, s-24]
```

Interpretación: `loadDashboard` (limit 7) terminó durante la página 2 (`offset=100`). El slice compartido se redujo a 7 y la página 2 se fusionó con él: 27 filas visibles de 120, 93 huecos. `loadPendingAudits` no tiene token (`shifts_cubit.dart:189-224`), a diferencia de `loadDashboard` (`138-185`).

## Sondas de la tercera auditoría (regresión de fixes)

Ejecutadas contra `e9e53a6`; 7/7 verdes con salidas corregidas:

```text
COLLISION ... dbVersion=9 payloadSchema=9
COLLISION restoreRight=true ... afterName=Original

OVERLAP version=9 rows=[{id: global, ...}]

PAST addException right=false ...
PAST bypassed=false cleanupBlocked=true

PENDING total=260 returned=200 first=2025-09-17 last=2025-03-02
PENDING nextOffset returned=60 first=2025-03-01 last=2025-01-01

EVENING ended_morning=[]
EVENING audited_only=[]
EVENING overnight=[202612122:... Hay guardia planificada...]

V2 shifts=[... status: REPLANIFICADO ...]
V2 audited_with_pending=[]

SAME ... status: AUDITADO
SAME assignments=[... attendance_status: PRESENTE, balance_impacted: 1]
SAME audited_with_pending=[]
```

## Referencias de código

| Ubicación | Qué muestra |
|---|---|
| `lib/database/app_database.dart:154-173` | Migración `<5` solo crea `trg_ledger_au` y dos índices. |
| `lib/database/app_database.dart:652-705` | Base nueva crea AI/AD/AU y todos los índices. |
| `lib/database/app_database.dart:215-275` | Consolidación v2 y movimiento de ledger. |
| `lib/database/app_database.dart:307-363` | `_mergeDuplicateAssignments` y `StateError`. |
| `lib/database/app_database.dart:399-421` | Limpieza de excepciones solo en `_migrateV9`. |
| `lib/core/services/backup_service.dart:163-240` | Restore inserta tablas sin normalizar. |
| `lib/core/services/backup_service.dart:242-279` | Validación de payload solo de forma/versión. |
| `lib/features/shifts/presentation/cubit/shifts_cubit.dart:138-224` | Dashboard con token; pendientes sin token. |
| `lib/features/shifts/presentation/pages/home_page.dart:381-390` | Offset basado en largo del slice compartido. |
| `lib/features/shifts/data/repositories/shift_repository_impl.dart:564-590` | Recompensa de refuerzo depende de `isSubstitute`. |

## Inventario de sondas

| Archivo | Tipo | Hallazgo |
|---|---|---|
| `probe_legacy_triggers_test.dart` | diagnóstico + control | T4-01 |
| `probe_restore_v8_exceptions_test.dart` | diagnóstico | T4-02 |
| `probe_v2_substitute_metadata_test.dart` | diagnóstico | T4-03 |
| `probe_v2_ledger_double_test.dart` | diagnóstico | T4-04 |
| `probe_pending_race_test.dart` | diagnóstico | T4-05 |

Todas usan `_audit_support.dart` con `%TEMP%/rondon_audit4_*`; no tocan la base real.

## Limitaciones

- Los fixtures v2 son mínimos; no reproducen triggers de versiones históricas concretas. T4-01 aplica a bases sin AI/AD, incluido el esquema previo a `90d5871` y los fixtures oficiales.
- No se probó restauración desde Google Drive real; usa el mismo `restoreBackup`.
- No se probaron notificaciones visuales reales.
- La carrera T4-05 se reprodujo con un repositorio con compuerta, no con latencia real de disco; la secuencia de eventos es la misma.
- Los tests de rendimiento existentes no miden bases migradas sin índices.
