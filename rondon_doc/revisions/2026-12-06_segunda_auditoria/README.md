# Segunda auditoría del core · 2026-12-06

> Revisión hecha **sin usar la documentación funcional como fuente de verdad**. Se leyó únicamente `rondon_doc/agent/08_DECISIONS.md` porque el usuario lo indicó explícitamente, y se contrastó cada decisión con el código y con ejecuciones reales. El resto de `rondon_doc` no se usó para interpretar reglas.

## Contexto

La primera auditoría encontró 45 hallazgos. En los commits posteriores se corrigieron los P0 y buena parte de los P1/P2:

- `e9b3277` · correcciones de la revisión externa.
- `1398df0` · snapshot de plantilla, reapertura de auditoría, change log, excepciones y backup.
- `f529cb5` · change log que sobrevive al borrado, baja guiada y limpieza de excepciones.
- `3898302` · notificaciones locales reales y `EN_CURSO` derivado.
- `38b8a1d` · export/import y Google Drive.
- `1fe895f` · timeout del consentimiento de Google.

Esta segunda auditoría verifica esas correcciones, revisa los módulos nuevos y busca casos extremos que no están cubiertos por la suite (79 tests base + 16 sondas).

## Veredicto

La deuda grande de la primera auditoría está **mayoritariamente cerrada**. El motor y la contabilidad ya no tienen los agujeros P0 de antes. Sin embargo, la nueva capa de producto introdujo **una frontera temporal mal resuelta** (turnos de hoy ya terminados y excepciones sobre fechas pasadas) y **un fallo que rompe el historial después de borrar un turno**. También hay una regresión de rendimiento al cargar todo el histórico para el dashboard y los recordatorios.

No usaría la app con datos reales sin corregir al menos S-01 y S-02.

## Top hallazgos

| ID | Severidad | Hallazgo | Impacto |
|---|---|---|---|
| S-01 | P0 | La frontera “pasado / hoy ya terminado” es inconsistente: excepciones borran turnos pasados o en curso; turnos de hoy ya terminados se pueden editar, sustituir o eliminar; dar de baja a un vecino borra su turno de hoy ya terminado. | Pérdida de asistencia y bypass de la auditoría. |
| S-02 | P1 | El historial de cambios queda ilegible tras cualquier borrado de turno: `shift_id` pasa a `NULL` y la entidad lo castea a `String`. | La pantalla D-021/D-027 deja de funcionar tras usar “Eliminar turno”. |
| S-03 | P1 | El dashboard y el planificador de recordatorios cargan **todo** el histórico (desde 2000) con consultas N+1; el arranque espera ese trabajo. | Arranque lento con años de datos; se agrava en móvil. |
| S-04 | P1 | Restaurar un backup anterior a v8 elimina los ajustes de notificación; los switches devuelven `Right` pero no persisten. | Configuración de recordatorios silenciosamente ignorada. |
| S-05 | P1 | El recordatorio matutino solo se programa para hoy, no para los 7 días de la ventana que promete D-030. | Si la app no se abre a diario, no hay aviso de auditorías pendientes. |
| S-06 | P1 | Dar de baja a un vecino o crear una excepción no reprograma los recordatorios ni refresca las demás vistas. | Avisos con personas/turnos que ya no existen. |
| S-07 | P2 | El historial se corta en 500 filas sin paginación ni aviso. | Historia incompleta en instalaciones grandes. |
| S-08 | P2 | La foto de plantilla guarda `display_order = 0`; el calendario pierde el orden de las plantillas. | Orden no determinista. |
| S-09 | P2 | `v2 → v3` sigue borrando turnos duplicados con sus asignaciones; no hay test de esa migración. | Pérdida silenciosa de asistencia en upgrades antiguos. |
| S-10 | P2 | `resolveDefaultDatabasePath()` se ejecuta en un test sin aislar `APPDATA` y puede copiar el legado real. | El test puede tocar datos del usuario. |
| S-11 | P2 | Excepciones sin índice único y sin validación global vs. por plantilla. | Duplicados/ambigüedad. |
| S-12 | P2 | Restaurar desde Drive o archivo no crea una copia local previa automática. | Un restore equivocado no tiene vuelta atrás inmediata. |
| S-13 | P2 | Cambios de excepciones/baja no refrescan `ShiftsCubit` ni el rango del calendario. | UI obsoleta tras una operación destructiva. |
| S-14 | P2 | `deleteShift` puede borrar un turno con asistencia decidida si no hay ledger (datos legacy/importados). | Se pierde la decisión de asistencia. |
| S-15 | P2 | `setNeighborActive` puede quitar asignaciones de un turno auditado con `PENDIENTE` legacy. | Auditoría parcial inconsistente. |
| S-16 | P2 | `generateShiftsRange` no tiene token/guardia de concurrencia. | Doble clic puede lanzar dos generaciones. |
| S-17 | P3 | `getChangeLog(shiftId:)` no encuentra el turno después de borrarlo, aunque la fila tenga `shift_date`. | Filtro vacío tras borrado. |
| S-18 | P3 | El test de migración v5 usa un esquema incompleto (sin ledger/asignaciones). | Falsa confianza en la migración. |
| S-19 | P3 | `dart_test.yaml` sigue diciendo que los tests comparten la base real. | Comentario obsoleto. |
| S-20 | P3 | Copy de eliminar excepción: “Se volverá a planificar” (no ocurre automáticamente). | Expectativa incorrecta. |
| S-21 | P3 | WhatsApp no normaliza a E.164. | Números locales no abren chat. |
| S-22 | P3 | Logs con nombres/PII y errores SQLite crudos en UI. | Privacidad y UX. |

## Lo que quedó bien (verificado)

- R-01: conflicto de mismo día ya no se oculta tras descanso blando; test dedicado.
- R-02: editar vecino ya no pisa `balance`; test de ledger.
- R-03: sustitución valida cupo/mínimo de activos; tests.
- R-04: ruta de escritorio fuera de `.dart_tool`; `DbHarness` usa temporal.
- R-05: auditoría parcial rechazada; test.
- R-06: corrección falta↔presente con asiento compensatorio; test.
- R-07: auditoría solo después de `ends_at`; test con reloj.
- R-08/R-19: snapshot de plantilla; test de historial inmutable.
- R-09/R-10: under-quota y add a déficit corregidos; tests.
- R-11/D-020: `minDays >= 1`; test de settings.
- R-12: pendientes ya no se limitan a 45 días; seed coherente.
- R-13: status/cobertura coherente en las seis semillas (invariante 0 filas).
- R-14: género duro en todos los caminos; test.
- R-16: no se sustituye a un refuerzo; test.
- R-18/R-19: `safeEmit` y tokens de petición en cubits.
- R-20: auditoría inicia en `PENDIENTE` y bloquea guardar; UI.
- R-21: reapertura y borrado existen; tests.
- R-22: baja de vecino en lugar de borrado duro; test.
- R-23: notificaciones locales y `EN_CURSO` derivado.
- R-25: seed en una sola transacción.
- R-27/R-28: trigger de UPDATE y fechas UTC corregidos; tests.
- R-29: swap con inactivo bloqueado.
- R-38/R-39: orden y `display_order` al crear.
- R-40: pantalla de historial (con el bug S-02).

## Contenido de la carpeta

| Archivo | Contenido |
|---|---|
| `00_RESUMEN_EJECUTIVO.md` | Veredicto, conteos y prioridades. |
| `01_HALLAZGOS_CRITICOS.md` | S-01 (frontera temporal). |
| `02_HALLAZGOS_ALTOS.md` | S-02 a S-06. |
| `03_HALLAZGOS_MEDIOS.md` | S-07 a S-16. |
| `04_HALLAZGOS_BAJOS.md` | S-17 a S-22. |
| `05_CASOS_EXTREMOS.md` | Matriz de escenarios nuevos. |
| `06_COBERTURA_DE_PRUEBAS.md` | 79 tests base + 16 sondas, huecos. |
| `07_PLAN_DE_REMEDIACION.md` | Fases y criterios de aceptación. |
| `08_ANEXO_EVIDENCIAS.md` | Comandos y salidas. |
| `tools/` | Sondas, invariantes SQL y script de ejecución. |

## Cómo reproducir

```powershell
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-06_segunda_auditoria\tools\run_audit.ps1
```

Las sondas usan `AppDatabase.databasePathOverride` y un directorio temporal; **no tocan la base real**. La suite base también usa `DbHarness` temporal.

## Estado de la ejecución

- `flutter analyze`: **0 issues**.
- Suite base: **79/79 OK**.
- Sondas de esta auditoría: **16/16 OK** (diagnóstico, no aserciones de CI).
- Invariantes de las seis semillas: **0 filas** en balance, auditoría parcial, doble reserva, sobrecupo, status/cobertura, snapshot incompleto, settings de notificación y descanso.
- Repositorio limpio (sin cambios de `lib/` en esta revisión); solo se añadió esta carpeta.
