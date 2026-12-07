# Herramientas de revisión

## Contenido

| Archivo | Para qué sirve |
|---|---|
| `run_review.ps1` | Copia el proyecto a una carpeta temporal, ejecuta analyzer, suite base y sondas. No toca la base real. |
| `probes/_review_support.dart` | Harness de BD y fixtures de las sondas. Aborta si no puede borrar la base. |
| `probes/probe_core_findings_test.dart` | R-02, R-03, R-05, R-06, R-09, R-10, R-27, R-28. |
| `probes/probe_more_findings_test.dart` | R-01, R-06, R-11, R-15, R-16, R-29. |
| `probes/probe_audit_timing_test.dart` | R-07 y R-17. |
| `probes/probe_state_findings_test.dart` | R-08, R-12, R-18, R-19. |
| `probes/invariant_audit_test.dart` | Auditoría de invariantes sobre cada escenario de semilla (R-13). |
| `sql/invariant_checks.sql` | Consultas de solo lectura para auditar una base existente. |

## Ejecución segura

```powershell
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-06_primera_auditoria\tools\run_review.ps1
```

Opciones:

```powershell
# Omitir la suite base y ejecutar solo las sondas
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-06_primera_auditoria\tools\run_review.ps1 -SkipBaseTests

# Conservar la copia temporal para inspeccionarla
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-06_primera_auditoria\tools\run_review.ps1 -KeepTemp
```

Salida esperada:

- `flutter analyze` sin issues.
- Suite base: 39 tests OK.
- Sondas: 25 tests OK, con líneas `HIDDEN-SAMEDAY`, `STALE-BALANCE`, `PARTIAL-AUDIT`, `OVERLAP`, etc.
- `invariant_audit_test`: reporta 1 fila en `demoFull`, 6 en `edgeRest` y 2 en `edgeGender` (R-13).

El log se copia a `tools/last_run.log` (ignorado por git).

## Ejecución manual de una sonda

**No se debe ejecutar contra la base real.** El harness exige la variable `RONDON_REVIEW_ALLOW_DB=1` para borrar la base, como segunda barrera. La forma segura es usar `run_review.ps1`, que trabaja sobre una copia temporal.

Si aun así se quiere ejecutar manualmente:

1. Hacer una copia del proyecto en una carpeta temporal.
2. Dentro de la copia, copiar `probes/*.dart` a `test/revisions/`.
3. Definir la variable **solo en esa copia**:

```powershell
$env:RONDON_REVIEW_ALLOW_DB = '1'
flutter test --no-pub test/revisions/probe_core_findings_test.dart
```

`ReviewHarness.reset()` lanzará un error si:

- falta `RONDON_REVIEW_ALLOW_DB=1`, o
- la base sigue bloqueada por la app.

Eso es intencional: evita borrar la base real por accidente.

## Auditoría SQL de una base existente

Abrir `rondon.db` en modo solo lectura con `sqlite3`, DB Browser for SQLite o similar y ejecutar `sql/invariant_checks.sql`.

Cada consulta debe devolver 0 filas. Las que más importan:

1. `balance != SUM(ledger.delta)` → R-02/R-27.
2. `AUDITADO` con `PENDIENTE` → R-05.
3. Doble reserva efectiva por vecino/fecha → R-01/R-11.
4. Sobre cupo → R-30.
5. `status` vs cobertura derivada → R-13.
6. Trigger de update de ledger → R-27.

## Convertir una sonda en test permanente

1. Copiar el caso a `test/regression/`.
2. Reemplazar `ReviewHarness` por el harness definitivo con ruta temporal.
3. Cambiar `print` por `expect`.
4. Añadir el caso a la matriz de `06_COBERTURA_DE_PRUEBAS.md`.

## Notas

- Las sondas imprimen evidencia y no fallan a propósito: son de diagnóstico, no de CI.
- `probe_state_findings_test.dart` usa `mocktail` para simular latencia; no necesita BD real para R-18/R-19, pero sí para el resto.
- `invariant_audit_test.dart` carga cada `SeedScenario` y ejecuta las mismas consultas del SQL.
- Si se cambia el esquema, actualizar `sql/invariant_checks.sql` y las consultas de `invariant_audit_test.dart`.
