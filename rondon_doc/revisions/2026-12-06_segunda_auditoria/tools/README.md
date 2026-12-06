# Herramientas · segunda auditoría

## Contenido

| Archivo | Uso |
|---|---|
| `run_audit.ps1` | `flutter analyze`, suite base y sondas. |
| `probes/_audit_support.dart` | Harness temporal y fixtures. Nunca usa la base real. |
| `probes/probe_change_log_null_test.dart` | S-02/S-17: historial tras borrado. |
| `probes/probe_ended_today_test.dart` | S-01: turno de hoy ya terminado. |
| `probes/probe_exception_past_test.dart` | S-01: excepción sobre fecha pasada. |
| `probes/probe_backup_settings_test.dart` | S-04: backup v7 sin claves de notificación. |
| `probes/probe_reminder_window_test.dart` | S-05: ventana de 7 días. |
| `probes/probe_performance_test.dart` | S-03: N+1 en lectura amplia. |
| `probes/invariant_audit_test.dart` | Invariantes de las seis semillas. |
| `sql/invariant_checks.sql` | Consultas de solo lectura para una base existente. |

## Ejecución

```powershell
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-06_segunda_auditoria\tools\run_audit.ps1
```

El script ejecuta:

1. `flutter analyze --no-pub`
2. `flutter test --no-pub`
3. `flutter test --no-pub <carpeta de sondas>`

El log se guarda en `tools/last_run.log` (ignorado por git).

## Seguridad

- `AuditHarness.reset()` crea `Directory.systemTemp/rondon_audit2_*` y asigna `AppDatabase.databasePathOverride`.
- No abre, borra ni copia la base de la app.
- No necesitas cerrar la app para ejecutar estas sondas.
- La suite base usa `DbHarness` temporal (aunque `test/database/app_database_path_test.dart` sigue teniendo el riesgo S-10).

## Salidas esperadas

```text
ADD applied=true
DELETE right=true
GET-CHANGE-LOG right=false ... type 'Null' is not a subtype of type 'String'
```

```text
PREVIEW past.canApply=true past.safe=1
CREATE past right=true value=1
```

```text
ENDED-REMOVE applied=true
ENDED-SUB right=true
ENDED-DELETE right=true
```

```text
KEYS after restore=0
TOGGLE right=true before=true after=true
```

```text
REMINDERS total=8 mornings=[...] evenings=[7 ...]
```

```text
PERF shifts=300 elapsedMs=188
```

Las sondas imprimen evidencia y **no fallan a propósito**: son de diagnóstico, no de CI. Para convertirlas en tests, cambiar `print` por `expect` y moverlas a `test/regression/`.

## SQL

Abrir una copia de `rondon.db` en modo lectura y ejecutar `sql/invariant_checks.sql`. Las consultas 1–10 deben devolver 0 filas; 11–13 son informativas.

## Extender

- Añadir un fixture en `_audit_support.dart`.
- Crear `probe_<tema>_test.dart` con `setUpAll(AuditHarness.initFfi)` y `setUp(AuditHarness.reset)`.
- Ejecutar solo esa sonda con `flutter test --no-pub <ruta>`.
- Documentar la salida en `08_ANEXO_EVIDENCIAS.md`.
