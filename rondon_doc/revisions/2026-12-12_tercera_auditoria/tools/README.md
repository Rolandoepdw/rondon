# Herramientas · Tercera auditoría

## Contenido

| Archivo | Uso |
|---|---|
| `run_audit.ps1` | `flutter analyze`, suite base y sondas de esta revisión. |
| `probes/_audit_support.dart` | Harness temporal y fixtures. Nunca usa la base real. |
| `probes/probe_v2_migration_audit_test.dart` | T-01: `AUDITADO` con `PENDIENTE` tras consolidar v2. |
| `probes/probe_v2_same_neighbor_test.dart` | T-01: decisión del duplicado perdida para el mismo vecino. |
| `probes/probe_reminder_evening_test.dart` | T-02: aviso nocturno para turno terminado/auditado. |
| `probes/probe_pending_limit_test.dart` | T-03/T-04: 200 de 260 y resto solo con offset. |
| `probes/probe_exception_past_test.dart` | T-05: `addException` acepta fecha pasada. |
| `probes/probe_exception_overlap_test.dart` | T-06: v9 conserva global + plantilla. |
| `probes/probe_backup_collision_test.dart` | T-07 y control negativo del backup de seguridad. |
| `sql/invariant_checks.sql` | Consultas de solo lectura para una copia de la base. |

## Ejecución

```powershell
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-12_tercera_auditoria\tools\run_audit.ps1
```

El script ejecuta:

1. `flutter analyze --no-pub`
2. `flutter test --no-pub`
3. `flutter test --no-pub <carpeta de sondas>`

El log se guarda en `tools/last_run.log` (ignorado por git).

## Seguridad

- `AuditHarness.reset()` crea `%TEMP%/rondon_audit2_*` y asigna `AppDatabase.databasePathOverride`.
- `AuditHarness.cleanup()` cierra la base y borra el directorio.
- No abre, borra ni copia la base de la app.
- No necesitas cerrar la app para ejecutar estas sondas.
- La suite base usa `DbHarness` temporal.

## Salidas esperadas

```text
V2 audited_with_pending=[{id: keep, ... attendance_status: PENDIENTE}]
```

```text
SAME assignments=[... attendance_status: PENDIENTE ...]
SAME ledger=[... delta: 1]
SAME audited_with_pending=[...]
```

```text
EVENING ended_morning=[...]
EVENING audited_only=[...]
EVENING overnight=[...]
```

```text
PENDING total=260 returned=200 ...
PENDING nextOffset returned=60 ...
```

```text
PAST addException right=true ...
PAST cleanupBlocked=true
```

```text
OVERLAP version=9 rows=[global, specific]
```

```text
COLLISION ... dbVersion=9 payloadSchema=8
COLLISION restoreRight=true
COLLISION files=2 pathExists=true afterName=Original
```

Las sondas imprimen evidencia y **no fallan a propósito**: son de diagnóstico, no de CI. Para convertirlas en tests, cambiar `print` por `expect` y moverlas a `test/regression/`.

## SQL

Abrir una **copia** de `rondon.db` en modo lectura y ejecutar `sql/invariant_checks.sql`. Las consultas marcadas “debe devolver 0” no deberían devolver filas. Las informativas sirven para medir deuda.

## Extender

- Añadir un fixture en `_audit_support.dart`.
- Crear `probe_<tema>_test.dart` con `setUpAll(AuditHarness.initFfi)` y `setUp(AuditHarness.reset)`.
- Ejecutar solo esa sonda con `flutter test --no-pub <ruta>`.
- Documentar la salida en `07_ANEXO_EVIDENCIAS.md`.
