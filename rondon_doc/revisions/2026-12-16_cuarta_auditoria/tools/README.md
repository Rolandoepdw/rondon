# Herramientas · Cuarta auditoría

## Contenido

| Archivo | Uso |
|---|---|
| `run_audit.ps1` | `flutter analyze`, suite base y sondas de esta revisión. |
| `probes/_audit_support.dart` | Harness temporal y fixtures. Nunca usa la base real. |
| `probes/probe_legacy_triggers_test.dart` | T4-01: triggers/índices y balance en v2→v9 vs v9 nueva. |
| `probes/probe_restore_v8_exceptions_test.dart` | T4-02: restore v8 con excepciones duplicadas/solapadas. |
| `probes/probe_v2_substitute_metadata_test.dart` | T4-03: pérdida de `is_substitute`/perfil y recompensa. |
| `probes/probe_v2_ledger_double_test.dart` | T4-04: doble ledger `+1` en consolidación. |
| `probes/probe_pending_race_test.dart` | T4-05: dashboard pisa “Cargar más” y salta pendientes. |
| `sql/invariant_checks.sql` | Consultas de solo lectura para una copia de la base. |

## Ejecución

```powershell
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-16_cuarta_auditoria\tools\run_audit.ps1
```

El script ejecuta:

1. `flutter analyze --no-pub`
2. `flutter test --no-pub`
3. `flutter test --no-pub <carpeta de sondas>`

El log se guarda en `tools/last_run.log` (ignorado por git).

## Seguridad

- `AuditHarness.reset()` crea `%TEMP%/rondon_audit4_*` y asigna `AppDatabase.databasePathOverride`.
- `AuditHarness.cleanup()` cierra la base y borra el directorio.
- No abre, borra ni copia la base de la app.
- No necesitas cerrar la app para ejecutar estas sondas.

## Salidas esperadas

```text
LEGACY-AFTER triggers=[trg_ledger_au] ledgerRows=1 net=-1 balance=0
FRESH-AFTER  triggers=[trg_ledger_ad, trg_ledger_ai, trg_ledger_au]
FRESH-AFTER  ledgerRows=1 net=-1 balance=-1
```

```text
RESTORE-OVERLAP right=true rows=[global, specific]
RESTORE-DUP right=false ... UNIQUE constraint failed ... rows=0
```

```text
SUBMETA after-migration=[... is_substitute: 0, substitute_for_neighbor_id: null ...]
SUBMETA reopenRight=true auditRight=true net=0 expectedNet=1 rewardLost=true
```

```text
DOUBLE assignments=1 ledgerRows=2 net=2 balance=2
```

```text
RACE initial=100 total=120
RACE after-dashboard=7 total=120
RACE final=27 total=120 missing=93
```

Las sondas imprimen evidencia y **no fallan a propósito**: son de diagnóstico, no de CI. Para convertirlas en tests, cambiar `print` por `expect` y moverlas a `test/regression/`.

## SQL

Abrir una **copia** de `rondon.db` en modo lectura y ejecutar `sql/invariant_checks.sql`. Las consultas 1–16 deberían devolver 0 filas; las 17–20 son informativas.

La consulta 2 verifica que existan los tres triggers del ledger; una base migrada desde v2/v3/v4 sin triggers previos devolverá `trg_ledger_ai` y `trg_ledger_ad` como faltantes.

## Extender

- Añadir un fixture en `_audit_support.dart`.
- Crear `probe_<tema>_test.dart` con `setUpAll(AuditHarness.initFfi)` y `setUp(AuditHarness.reset)`.
- Ejecutar solo esa sonda con `flutter test --no-pub <ruta>`.
- Documentar la salida en `08_ANEXO_EVIDENCIAS.md`.
