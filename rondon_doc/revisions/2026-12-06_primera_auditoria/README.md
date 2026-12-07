# Revisión del core de Rondón

> Revisión hecha **sin leer la documentación de `rondon_doc`** (salvo esta carpeta de resultados), para juzgar el código por lo que realmente hace. Se leyó `../../../lib`, `../../../test`, `../../../pubspec.yaml`, `../../../dart_test.yaml` y se ejecutaron analyzer, suite de pruebas y sondas reproducibles.

## Veredicto en una línea

La arquitectura está bien separada y el motor de planificación tiene una base sólida, pero **el núcleo contable y de reglas tiene fugas que pueden producir dobles reservas, balances incorrectos y auditorías irreversibles mal cerradas**. No lo consideraría listo para gestionar puntos reales de vecinos sin corregir al menos los hallazgos P0.

## Contenido

| Archivo | Qué contiene |
|---|---|
| `00_RESUMEN_EJECUTIVO.md` | Veredicto, top 10, conteo por severidad y qué se ejecutó. |
| `01_HALLAZGOS_CRITICOS.md` | P0: corrupción de datos, bypass de reglas duras, auditoría y persistencia. |
| `02_HALLAZGOS_ALTOS.md` | P1: reglas de negocio, concurrencia de estado y flujos que mienten. |
| `03_HALLAZGOS_MEDIOS.md` | P2: integridad secundaria, rendimiento, migraciones, UX con impacto. |
| `04_HALLAZGOS_BAJOS.md` | P3: detalles, copys, código muerto y deuda menor. |
| `05_CASOS_EXTREMOS.md` | Matriz de escenarios límite: esperado vs. actual vs. test. |
| `06_COBERTURA_DE_PRUEBAS.md` | Inventario de tests, qué prueban de verdad y qué falta. |
| `07_PLAN_DE_REMEDIACION.md` | Plan por fases con criterios de aceptación. |
| `08_ANEXO_EVIDENCIAS.md` | Comandos, salidas y referencias exactas a líneas. |
| `tools` | Sondas ejecutables, auditor de invariantes SQL y script de revisión aislada. |

## Severidades

- **P0 · Crítico**: puede corromper datos, saltarse una regla dura o hacer perder información sin aviso.
- **P1 · Alto**: decisión de negocio incorrecta, estado inconsistente visible o pérdida de confianza en el historial.
- **P2 · Medio**: impacto real pero acotado, deuda de diseño, rendimiento o UX que induce errores.
- **P3 · Bajo**: detalle, copy, código muerto o mejora de mantenibilidad.

## Cómo reproducir

La app y los tests usan la misma base de datos de escritorio (`../../../.dart_tool/sqflite_common_ffi/databases/rondon.db`). **No ejecutes los tests con la app abierta**: el `deleteDatabase` de los tests falla silenciosamente y la suite termina contra datos vivos. Para revisar sin riesgo:

```powershell
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-06_primera_auditoria\tools\run_review.ps1
```

El script copia el proyecto a una carpeta temporal, ejecuta `pub get`, `analyze`, la suite base y las sondas, y guarda el log en `tools/last_run.log`. Ver `tools/README.md`.

## Estado de la ejecución en esta revisión

- `flutter analyze`: **0 issues**.
- Suite base en copia limpia: **39/39 tests OK**.
- Suite base en el repo con la app abierta: **25 OK / 14 fallos**, todos por la base de datos bloqueada; evidencia directa del hallazgo R-04.
- Sondas de revisión: **25/25 ejecutan y reproducen los hallazgos** descritos.
- Auditor de invariantes: la semilla `demoFull` ya contiene **1 turno con status incoherente** (`shift-p0-tpl-dawn`: 3/3 personas, 1 activo, status `DEFICIT_OPERATIVO`), y `edgeRest`/`edgeGender` contienen 8 más.

## Nota de imparcialidad

No se usaron los documentos `rondon_doc/*.md` ni los `agent/*.md` para interpretar reglas. Las conclusiones salen de contratos implícitos en el código, los tests existentes, los nombres del dominio y el comportamiento observado en SQLite. Cuando una regla es ambigua (por ejemplo, qué significa exactamente “3 días de descanso”), se señala como ambigüedad y no como bug.
