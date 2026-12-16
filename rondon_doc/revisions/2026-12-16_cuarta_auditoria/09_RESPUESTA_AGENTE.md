# Respuesta del agente · Cuarta auditoría

## Veredicto

Se corrigieron los **seis hallazgos T4-01..T4-06**. El P0 de contabilidad en bases migradas queda cerrado: toda migración termina con los tres triggers del ledger, todos los índices principales y el balance reconciliado con `SUM(delta)`. El restore normaliza excepciones legacy, la consolidación v2 conserva metadatos de refuerzo y reconcilia un solo impacto en el ledger, la paginación de pendientes queda aislada de las recargas del dashboard, y una migración conflictiva muestra una pantalla de recuperación con copia de la base y reintento.

Verificación final: **111 tests verdes** en total (la suite base crece de 103 a **111**), `flutter analyze` limpio, sondas 7/7 de la cuarta auditoría y 7/7 de la tercera con el comportamiento esperado, y build/arranque Windows release correcto. *(Ver nota de ejecución al final.)*

## Estado por hallazgo

| ID | Estado | Cambio |
| :--- | :--- | :--- |
| T4-01 | FIXED | `_ensureLedgerTriggers` y `_ensureIndexes` son idempotentes y compartidos por `_createDB` y `_onUpgrade`; `_reconcileLedgerBalances` restaura `neighbors.balance = SUM(ledger)` al final de la migración. Bases v2/v3/v4/v5 migradas tienen los mismos triggers (`trg_ledger_ai/ad/au`) e índices que una v9 nueva; auditar y reabrir mueven el balance (`-1` → `0`). |
| T4-02 | FIXED | `normalizeScheduleExceptionRows` es la regla pura compartida por `_migrateV9` y `restoreBackup`. Un backup v8 con dos excepciones idénticas restaura `Right` conservando una; con global + específica conserva solo la global. |
| T4-03 | FIXED | Al transferir decisión del duplicado al keeper se copian `is_substitute`, `substitute_for_neighbor_id` y `effective_operational_profile`. Reabrir y re-auditar un refuerzo conserva `net=1` y el perfil `SUPPORT`. |
| T4-04 | FIXED | La reconciliación de ledger por vecino conserva un solo impacto compatible con la decisión; `PRESENTE/PRESENTE` de refuerzos con dos `+1` deja `net=1` y un solo asiento, `FALTA/FALTA` deja `net=-1`, los pares de corrección `+1/-1` se preservan si el neto coincide, y un conflicto irreconciliable aborta con rollback. |
| T4-05 | FIXED | `ShiftsState.pendingSheetShifts` es la lista propia de la hoja y `loadPendingAudits` usa `_pendingRequest`; `loadDashboard` actualiza su slice de 7 sin truncar la hoja. Con 120 pendientes y dashboard en medio de “Cargar más”, `RACE final=120 missing=0`. |
| T4-06 | FIXED | `MigrationConflictException` reemplaza el `StateError` con mensaje limpio y accionable. `main()` abre la base antes de arrancar la UI y, ante conflicto, muestra `MigrationRecoveryPage` con “Guardar copia de la base” (copia cruda al directorio `recovery/`) y “Reintentar”. Test de widget y copia de base v2 verificados. |

## Archivos principales

- `lib/database/app_database.dart` — helpers de triggers/índices, reconciliación de balances, transferencia de metadatos y reconciliación de ledger duplicado, `MigrationConflictException`, `activePath()`.
- `lib/database/schedule_exception_normalizer.dart` — regla pura compartida de normalización de excepciones.
- `lib/core/services/backup_service.dart` — normalización de excepciones antes de restaurar.
- `lib/core/services/database_recovery_service.dart` — copia cruda de la base al directorio `recovery/`.
- `lib/features/startup/presentation/pages/migration_recovery_page.dart` — pantalla de recuperación de migración.
- `lib/main.dart` — preflight de base, pantalla de recuperación y reintento.
- `lib/features/shifts/presentation/cubit/shifts_cubit.dart` y `home_page.dart` — `pendingSheetShifts`, token `_pendingRequest` y offset propio de la hoja.
- Tests nuevos/actualizados: `test/database/v2_migration_test.dart`, `test/database/v6_migration_test.dart`, `test/database/v9_migration_test.dart`, `test/integration/backup_restore_normalization_test.dart`, `test/integration/pending_audits_race_test.dart`, `test/widget/migration_recovery_page_test.dart`, `test/widget/pending_audits_sheet_test.dart`.

## Evidencia de ejecución

- `flutter analyze --no-pub`: **No issues found!**
- `flutter test --no-pub`: **111 tests, All tests passed!**
- Sondas de la cuarta auditoría (`flutter test --no-pub rondon_doc/revisions/2026-12-16_cuarta_auditoria/tools/probes`): **7/7 tests passed!**
  - T4-01: `LEGACY-AFTER triggers=[trg_ledger_ad, trg_ledger_ai, trg_ledger_au]`, `ledgerRows=1 net=-1 balance=-1`; mismo resultado que `FRESH-AFTER`.
  - T4-02: `RESTORE-OVERLAP right=true rows=[{id: global, ...}]`, `RESTORE-DUP right=true message=RIGHT rows=1`.
  - T4-03: `SUBMETA ... is_substitute=1 substitute_for_neighbor_id=n2 effective_operational_profile=SUPPORT`, `net=1 expectedNet=1 rewardLost=false balance=1`.
  - T4-04: `DOUBLE assignments=1 ledgerRows=1 net=1 balance=1`.
  - T4-05: `RACE final=120 total=120 missing=0 missingSample=[]`.
- Sondas de la tercera auditoría: **7/7 tests passed!** (`V2 audited_with_pending=[]`, `EVENING` filtrado, `PAST addException right=false`, `OVERLAP` solo global, `PENDING` paginable, `COLLISION dbVersion=9 payloadSchema=9`).
- `flutter build windows --release --no-pub`: **Built `build/windows/x64/runner/Release/rondon.exe`**.
- Arranque release con `APPDATA` temporal: proceso vivo, `rondon.db` creado (159744 bytes), proceso detenido y temporal eliminado.

### Nota de ejecución

La suite base pasó con **111 tests** en esta ronda (103 anteriores + 4 tests de
migración v2 nuevos + 2 de restore + 1 de carrera de pendientes + 1 de pantalla
de recuperación; además se actualizaron fixtures v5/v9). El fixture v5 se completó
con `shift_assignments`, `balance_ledger_records` y las columnas reales de
`neighbors` para que la migración se pruebe contra un esquema realista.

## Deuda restante

- S-18: siguen faltando fixtures completos v1, v3, v4, v6 y v7 (se mejoró v2/v5/v8).
- S-22: mapeo global de errores SQLite a mensajes de dominio y revisión de PII restante.
- T4-06: la app ya explica el conflicto, conserva una copia cruda y permite reintentar; la resolución automática de decisiones v2 incompatibles queda como decisión de producto (no se elige silenciosamente una asistencia).
- QA manual de notificaciones (aparición visual del toast) y plataformas Android/iOS/Linux sin dispositivo en esta máquina.
