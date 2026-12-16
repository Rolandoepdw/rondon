# Cobertura de pruebas

## Línea base

```text
flutter analyze --no-pub -> No issues found!
flutter test --no-pub    -> 103 tests, All tests passed!
```

La suite tiene 30 archivos y 103 tests. Los cambios de `e9e53a6` añadieron 12 tests sobre los 91 anteriores:

| Archivo nuevo/actualizado | Tests | Qué cubre |
|---|---:|---|
| `test/database/v2_migration_test.dart` | 4 | Consolidación de decisiones, mismo vecino, 3 duplicados, aborto y rollback. |
| `test/database/v9_migration_test.dart` | 1 | v8→v9 con excepción global + específica conserva solo global y backfills. |
| `test/integration/pending_audits_query_test.dart` | 2 | Frontera de fin en SQL y 2,200 turnos. |
| `test/widget/pending_audits_sheet_test.dart` | 1 | Hoja de 260 pendientes en 3 páginas. |
| `test/features/notifications/reminder_schedule_test.dart` | 5 | Turnos terminados/auditados no generan aviso nocturno. |
| `test/integration/reminder_coordinator_integration_test.dart` | 3 | Reprogramación tras auditar elimina aviso nocturno. |
| `test/integration/temporal_boundary_integration_test.dart` | 6 | `addException` y cleanup rechazan pasado sin tocar datos. |
| `test/integration/v6_product_decisions_integration_test.dart` | 13 | Schema real del backup, colisión de nombre y rechazo de schema 10. |
| Resto | 68 | Contabilidad, sustituciones, auditoría, catálogo, seeder, etc. |

## Qué está bien cubierto tras e9e53a6

- Consolidación v2 en memoria: `AUDITADO + PENDIENTE`, mismo vecino y rollback.
- Migración v9 con fixture v8 realista y limpieza de solapamientos.
- SQL de pendientes con casos de madrugada y en curso; prueba de 2,200 turnos.
- Paginación de la hoja con 260 filas y widget test.
- Validación de fecha futura compartida.
- Backup: schema real, colisión de nombre con reloj fijo y rechazo de schema futuro.
- Recordatorio nocturno relevante.

## Huecos que explican los hallazgos

### 1. La migración v2 no ejecuta una operación de ledger después

`v2_migration_test.dart` prueba la consolidación y el rollback, pero no audita/reabre el turno migrado. Nunca se consulta qué triggers quedaron creados en `sqlite_master` ni se compara `balance` con `SUM(ledger)`. Por eso T4-01 pasa en verde.

Los fixtures v2 tampoco incluyen triggers previos, así que representan el caso de base pre-trigger y exponen la omisión de la migración.

### 2. Restore v8 no tiene fixture de excepciones

`v6_product_decisions_integration_test.dart` prueba defaults de notificación y schema 10, pero no restaura un payload v8 con:

- dos excepciones idénticas,
- una global y otra por plantilla en la misma fecha.

Por eso T4-02 no aparece.

### 3. El caso del mismo vecino solo usa no-sustituto

El test `v2 duplicate consolidation preserves the decision of the same neighbor` usa `PRESENTE` con `is_substitute=0`, perfil `ACTIVE` y un solo ledger. No cubre:

- refuerzo (`is_substitute=1`, `substitute_for_neighbor_id`),
- perfil `SUPPORT`,
- dos ledger para el mismo vecino.

Por eso T4-03 y T4-04 pasan desapercibidos.

### 4. La paginación solo se prueba sin carreras

`pending_audits_sheet_test.dart` avanza páginas secuencialmente con `pumpAndSettle`, sin un `loadDashboard` concurrente. `ShiftsCubit` tiene tokens para dashboard/rango/candidatos, pero no para `loadPendingAudits`; ningún test verifica esa asimetría.

### 5. No hay test de fallo de migración en UI

El test de rollback comprueba versión 2 y filas, pero no cómo se muestra el error ni si el usuario puede recuperar/exportar sus datos.

## Sondas de esta revisión

| Sonda | Hallazgo | Resultado |
|---|---|---|
| `probe_legacy_triggers_test.dart` | T4-01 | Legado sin AI/AD; `balance=0` con ledger `-1`; base nueva correcta |
| `probe_restore_v8_exceptions_test.dart` | T4-02 | Duplicadas → `Left`; solapadas → ambas persisten |
| `probe_v2_substitute_metadata_test.dart` | T4-03 | `is_substitute=0`; `net=0` en vez de `1` |
| `probe_v2_ledger_double_test.dart` | T4-04 | 1 asignación, 2 ledger `+1`, net `2` |
| `probe_pending_race_test.dart` | T4-05 | 27 de 120; 93 filas saltadas |

## Tests recomendados

1. `v2_migration_test.dart`: tras migrar, auditar `FALTA`, comprobar `balance=-1`; reabrir, `balance=0`; consultar `sqlite_master` para triggers e índices.
2. `v6_product_decisions_integration_test.dart` o nuevo `backup_restore_normalization_test.dart`: v8 con excepciones duplicadas y solapadas.
3. `v2_migration_test.dart`: mismo vecino sustituto, verificar `is_substitute`, `substitute_for` y perfil; reabrir y re-auditar `PRESENTE` → net `+1`.
4. `v2_migration_test.dart`: mismo vecino `PRESENTE`/`PRESENTE` con ledger en ambos → net `+1` o aborto documentado.
5. `pending_audits_query_test.dart` o widget test: `loadDashboard` concurrente durante “Cargar más” → 120/120 sin huecos.
6. Test de error de migración con pantalla de recuperación (T4-06).

## Conclusión de cobertura

La suite creció en los bordes que la tercera auditoría señaló, pero cada corrección tiene un borde vecino sin cubrir: **triggers de migración, restore de excepciones, metadatos de sustitución, ledger duplicado y carreras de paginación**. Los 103 tests verdes no garantizan contabilidad correcta en bases migradas.
