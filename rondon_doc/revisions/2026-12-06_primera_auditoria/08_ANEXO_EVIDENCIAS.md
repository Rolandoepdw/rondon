# Anexo de evidencias

## Entorno

- Windows 10/11, PowerShell 5.
- Flutter/Dart del SDK instalado en la máquina.
- App `rondon` en ejecución durante la revisión (proceso `rondon`, PID variable), lo que bloquea `../../../.dart_tool/sqflite_common_ffi/databases/rondon.db`.
- Proyecto: `C:\Rolando\AProjects\rondon`.
- No se leyó la documentación funcional de `rondon_doc/*.md` ni `rondon_doc/agent/*.md`.

## Comandos base

### Analyzer

```powershell
flutter analyze --no-pub
# No issues found! (ran in 15.3s)
```

### Suite en el repo (con la app abierta)

```powershell
flutter test --no-pub
```

Resultado:

```text
+25 -14: Some tests failed.

Failing tests:
  assignment_change_integration_test.dart: adds an eligible neighbor to a vacancy
  assignment_change_integration_test.dart: moves an assignment to an empty target shift
  assignment_change_integration_test.dart: rejects a move into a full shift
  assignment_change_integration_test.dart: rejects a swap that duplicates a person on the target day
  ... y 10 más
```

Causa raíz (ejemplo):

```text
SqfliteFfiException(sqlite_error: 1555, UNIQUE constraint failed: shift_templates.id)
  parameters: template-1, ...
  path: C:\Rolando\AProjects\rondon\.dart_tool\sqflite_common_ffi\databases\rondon.db
```

La base estaba bloqueada por la app; `deleteDatabase` no borró y los `setUp` encontraron datos del test anterior.

### Suite en copia limpia

```powershell
# copia sin .git/build/.dart_tool/platformas
flutter pub get
flutter test --no-pub
# All tests passed! (39 tests base; 40 al incluir un scratch temporal)
```

### Script de revisión aislada

```powershell
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-06_primera_auditoria\tools\run_review.ps1
```

Hace copia temporal, `pub get`, `analyze`, suite base y sondas. Log en `tools/last_run.log`.

## Evidencia de la ruta de la base de datos

Sonda `test/scratch_db_reset_test.dart` (temporal, ya eliminada del repo):

```text
dbPath=C:\Rolando\AProjects\rondon\.dart_tool\sqflite_common_ffi\databases
exists-before=true file=true
factory=_SqfliteDatabaseFactoryImpl
exists-after-factory-delete=true file=true
exists-after-global-delete=true file=true
rows=7
```

`deleteDatabase` devuelve sin error pero el archivo sigue existiendo y accesible con datos. En una copia limpia:

```text
exists-after-factory-delete=false file=false
rows=0
```

Referencia de implementación de ffi:

```dart
// sqflite_common_ffi 2.3.6, lib/src/sqflite_ffi_impl_io.dart
String getDatabasesPathPlatform() {
  return absolute(join('.dart_tool', 'sqflite_common_ffi', 'databases'));
}
```

## Sondas de hallazgos

### `probe_core_findings_test.dart`

```text
ALLOWED=true applied=false
ALLOWED=false applied=false
ALLOWED=false codes=[RuleViolationCode.underQuotaNotAllowed]

ADD-TO-DEFICIT applied=false codes=[RuleViolationCode.targetQuota]

SUB-BREAKS-MINACTIVE isRight=true
SUB-BREAKS-MINACTIVE status=ShiftStatus.deficitOperativo active=1 effective=2

PARTIAL-AUDIT auditRight=true
PARTIAL-AUDIT status=ShiftStatus.auditado assignments=[n1:AttendanceStatus.presente, n2:AttendanceStatus.pendiente]
PARTIAL-AUDIT secondRight=true

STALE-BALANCE afterLedger=-1
STALE-BALANCE afterEdit=0 ledgerSum=-1

LEDGER-MOVE n1 -2->-2 n2 0->0 (expected n1=0 n2=-2)

LEDGER-TIME raw=2026-12-04 15:15:17 utcNow=2026-12-04 15:15:17.246196Z
           parsed=2026-12-04 15:15:17.000 parsedIsUtc=false
```

### `probe_more_findings_test.dart`

```text
HIDDEN-SAMEDAY codes=[RuleViolationCode.restPeriod:hard=false]
HIDDEN-SAMEDAY applied=true
HIDDEN-SAMEDAY assignments=[same-day, target]

AUDIT-REVERSAL substitutionRight=true
AUDIT-REVERSAL afterSubstitution=-1
AUDIT-REVERSAL auditRight=true
AUDIT-REVERSAL afterAudit=-1 attendance=[n1:AttendanceStatus.presente, n2:AttendanceStatus.presente]

SUB-OF-SUB secondRight=true n2Balance=-1

PAST-REMOVE applied=true ledger=0 status=ShiftStatus.deficitOperativo

INACTIVE-SWAP codes=[]

OVERLAP [2026-11-01:night:[n1], 2026-11-02:dawn:[n1]]
```

### `probe_audit_timing_test.dart`

```text
EARLY-AUDIT now=2026-12-04T10:05:56.360577 right=true balance=-1

REPLACEMENT-ID requested=shift-123 actual=null
```

### `probe_state_findings_test.dart`

```text
DASHBOARD-CUTOFF pending=[recent]

TEMPLATE-HISTORY before quota=1 deficit=false after quota=3 deficit=true name=Renamed timeline

EMIT-AFTER-CLOSE error=Bad state: Cannot emit new states after calling close

RANGE-RACE rangeStart=2026-11-01 00:00:00.000 ids=[oct]
```

### `invariant_audit_test.dart`

```text
[ HIGH ] status_vs_derived_coverage: 1 row(s)
  {shift_id: shift-p0-tpl-dawn, date: 2026-11-01, status: DEFICIT_OPERATIVO,
   target_quota: 3, min_active_profiles: 1, effective: 3, active: 1}
SCENARIO demoFull: {..., status_vs_derived_coverage: 1, ...}

[ HIGH ] status_vs_derived_coverage: 6 row(s)
SCENARIO edgeRest: {..., status_vs_derived_coverage: 6, ...}

[ HIGH ] status_vs_derived_coverage: 2 row(s)
  {shift_id: shift-p4-tpl-women, ... effective: 0, active: 0}
  {shift_id: shift-p5-tpl-men, ... effective: 0, active: 0}
SCENARIO edgeGender: {..., status_vs_derived_coverage: 2, ...}

SCENARIO edgeDeficit: {... status_vs_derived_coverage: 0 ...}
SCENARIO edgeAudit: {... status_vs_derived_coverage: 0 ...}
SCENARIO empty: {... status_vs_derived_coverage: 0 ...}
```

## Referencias exactas

### Base de datos / persistencia

- `lib/database/app_database.dart:31-48` · ruta y apertura.
- `lib/database/app_database.dart:50-95` · migraciones.
- `lib/database/app_database.dart:102-266` · esquema.
- `lib/database/app_database.dart:216-233` · triggers de ledger.
- `lib/database/app_database.dart:268-292` · change log.
- `dart_test.yaml:1-3` · concurrency 1 por compartir base.
- `test/support/db_harness.dart:12-17` · borrado de la base.

### Planner

- `lib/features/shifts/domain/services/schedule_planner.dart:13-126` · plan.
- `.../schedule_planner.dart:128-182` · cuadrillas.
- `.../schedule_planner.dart:184-231` · vacantes.
- `.../schedule_planner.dart:233-292` · seguridad.
- `.../schedule_planner.dart:328-339` · descanso.
- `lib/features/shifts/domain/usecases/generate_cycle_schedule.dart:73-129` · carga de existentes y guardado.

### Turnos, sustituciones y auditoría

- `lib/features/shifts/data/repositories/shift_repository_impl.dart:96-114` · save.
- `...:117-316` · executeSubstitution.
- `...:319-426` · audit.
- `...:441-481` · coverage status.
- `...:554-600` · changeAssignment.
- `...:602-927` · evaluate.
- `...:929-1042` · apply.
- `...:1140-1185` · availability.
- `...:1187-1202` · gender.
- `...:1204-1256` · coverage.

### Vecinos y ledger

- `lib/features/neighbors/domain/entities/neighbor.dart:77-89` · `toMap`.
- `lib/features/neighbors/data/repositories/neighbor_repository_impl.dart:70-85` · update.
- `...:99-127` · updateBalance.
- `...:129-162` · ledger history.
- `lib/features/neighbors/presentation/pages/neighbor_form_page.dart:178-201` · submit.

### Estado / UI

- `lib/features/shifts/presentation/cubit/shifts_cubit.dart:48-85` · copyWith.
- `...:125-181` · dashboard.
- `...:183-206` · loadRange.
- `...:268-299` · candidatos.
- `lib/features/shifts/presentation/cubit/shift_editor_cubit.dart:82-161` · editor.
- `lib/features/shifts/presentation/pages/audit_shift_page.dart:30-36` · default presente.
- `lib/features/shifts/presentation/pages/calendar_page.dart:151-165` · cambio de mes.
- `lib/features/shifts/presentation/widgets/shift_editor_sheet.dart:377-474` · preview.
- `lib/features/shifts/presentation/widgets/replacement_bottom_sheet.dart:27-124` · candidatos.

### Servicios

- `lib/core/services/notification_service.dart:9-44` · solo Android, sin llamadas.
- `lib/core/services/whatsapp_service.dart:6-21` · teléfono.
- `lib/features/messaging/domain/usecases/build_reminder_message.dart:5-48` · mensajes.

## Nota sobre los datos de la revisión

Las sondas usan `ReviewHarness.reset()`, que aborta si no puede borrar la base. Aun así, **no deben ejecutarse en el repo con la app abierta**. El script `run_review.ps1` es la vía segura. Las sondas no se incluyeron en `../../../test` para no romper la suite normal; viven en `tools/probes`.

## Estado del repo tras la revisión

- Solo se añadió `rondon_doc/revisions/2026-12-06_primera_auditoria/` (untracked).
- No se modificó código de `../../../lib`.
- No se modificaron tests existentes.
- No se ejecutó ninguna migración ni se borró la base real.
