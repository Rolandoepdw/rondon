# Resumen ejecutivo · Cuarta auditoría

## Método

- Base: commit `e9e53a6`, árbol limpio.
- Fuentes: código actual, tests, `flutter analyze`, `flutter test`, sondas propias y sondas de la tercera auditoría.
- Sin documentación funcional como fuente de verdad.
- Base de datos temporal aislada por sonda (`rondon_audit4_*`).

## Línea base

```text
flutter analyze --no-pub  -> No issues found! (28.4 s)
flutter test --no-pub     -> 103 tests, All tests passed!
sondas cuarta auditoría   -> 7 tests, All tests passed!
sondas tercera auditoría  -> 7 tests, All tests passed!
```

Las sondas de la tercera auditoría muestran sus correcciones activas: `V2 audited_with_pending=[]`, `EVENING ended_morning=[]`, `PAST addException right=false`, `OVERLAP rows=[global]`, `PENDING total=260` paginable y `payloadSchema=9`.

## Hallazgo crítico

### T4-01 · Una base migrada desde v2/v3/v4 queda sin triggers de INSERT/DELETE del ledger

`_onUpgrade` en `oldVersion < 5` solo crea `trg_ledger_au`. Una base nueva creada por `_createDB` tiene `trg_ledger_ai`, `trg_ledger_ad` y `trg_ledger_au`. Una base v2 migrada a v9 termina con solo `trg_ledger_au` (y sin `idx_shifts_date`, índices de asignaciones y de vecinos).

La sonda audita un turno como `FALTA` después de migrar v2→v9:

```text
LEGACY-BEFORE triggers=[trg_ledger_au]
LEGACY-AFTER  ledgerRows=1 net=-1 balance=0
FRESH-AFTER   triggers=[trg_ledger_ad, trg_ledger_ai, trg_ledger_au]
FRESH-AFTER   ledgerRows=1 net=-1 balance=-1
```

El ledger registra `-1`, pero `neighbors.balance` se queda en `0`. Lo mismo ocurre con cualquier sustitución, recompensa o reversión en una base migrada. Es una desincronización silenciosa de la contabilidad. Aplica a bases v2 creadas antes de que existieran los triggers (por ejemplo el esquema histórico de `4b3dafd`) y a los fixtures v2 del proyecto, que tampoco los incluyen; la migración debe garantizar los triggers en lugar de asumir que ya están.

## Resto de hallazgos

| ID | Severidad | Resumen | Evidencia |
|---|---|---|---|
| T4-02 | P1 · Alto | Restore de backup v8 no normaliza excepciones: duplicadas hacen fallar el restore, global+plantilla persisten. | `RESTORE-DUP right=false ... UNIQUE constraint failed`; `RESTORE-OVERLAP rows=[global, specific]` |
| T4-03 | P2 · Medio | Consolidación v2 pierde `is_substitute`, `substitute_for_neighbor_id` y perfil efectivo al transferir decisión. | `SUBMETA final is_substitute=0 ... net=0 expectedNet=1 rewardLost=true` |
| T4-04 | P2 · Medio | Consolidación v2 deja dos ledger `+1` para el mismo vecino y turno consolidado. | `DOUBLE assignments=1 ledgerRows=2 net=2 balance=2` |
| T4-05 | P2 · Medio | `loadPendingAudits` sin token: un dashboard en curso pisa “Cargar más”. | `RACE final=27 total=120 missing=93` |
| T4-06 | P3 · Bajo | Decisiones v2 incompatibles abortan con `StateError` crudo y base atascada en v2 sin reparación en la app. | Test `v2 consolidation aborts and rolls back`; código `app_database.dart:352` |

## Lo que la tercera auditoría ya cerró (verificado)

- No queda `AUDITADO + PENDIENTE` en los escenarios v2 adicionales; el keeper se degrada a cobertura cuando quedan pendientes.
- El aviso nocturno ignora turnos terminados y auditados; solo emite para el turno vigente.
- “Ver todas” pagina de 100 en 100; 260 pendientes recorren 100 + 100 + 60.
- El filtro de fin de turno está en SQL y cubre madrugada, mismo día y en curso.
- `addException` rechaza ayer y hoy; no inserta excepción.
- La migración v9 conserva solo la excepción global ante solapamiento.
- El backup declara `schemaVersion=9`, rechaza schema 10 y no colisiona en el mismo instante.
- El restore no pisa el archivo restaurado.

## Prioridad recomendada

1. **T4-01**: crear de forma idempotente los triggers `trg_ledger_ai`/`ad`/`au` y los índices faltantes en la migración (`CREATE TRIGGER IF NOT EXISTS ...`), y test que audite un turno después de migrar v2→v9 comprobando `balance == sum(ledger)`.
2. **T4-02**: normalizar la lista de `schedule_exceptions` del payload antes de insertarla en `restoreBackup` (misma regla que `_migrateV9`), y test de restore v8 con duplicadas y con solapadas.
3. **T4-03/T4-04**: al transferir una decisión, copiar también los metadatos de sustitución/perfil; reconciliar o abortar si hay ledger duplicado para el mismo vecino.
4. **T4-05**: dar a `loadPendingAudits` su propio contador de petición y hacer que `loadDashboard` no pise una lista paginada o que la hoja use un estado local.
5. **T4-06**: mensaje de error de dominio y una ruta de exportación/reparación para bases atascadas.

## Conclusión

La corrección de la tercera auditoría es real en los flujos que sus tests cubren, pero **introdujo y dejó al descubierto problemas de límites**: el más grave es la contabilidad de bases migradas desde v2/v3/v4. La app no debería usarse sobre una base antigua migrada hasta restaurar los triggers del ledger. El restore de backups v8 con excepciones duplicadas es la segunda brecha de recuperación.
