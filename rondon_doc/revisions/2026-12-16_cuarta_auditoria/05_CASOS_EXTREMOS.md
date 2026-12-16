# Casos extremos y escenarios límite

## 1. Bases migradas desde versiones antiguas

| Escenario | Estado actual | Qué debería pasar |
|---|---|---|
| Base v2 sin triggers → v9 | Solo queda `trg_ledger_au`; insertar ledger no mueve balance | Debe tener AI/AD/AU como una base nueva |
| Base v2 con triggers de `90d5871` → v9 | AI/AD sobreviven; AU se recrea | Correcto, pero la migración no debería depender de ello |
| Base v3/v4 sin triggers → v9 | Igual que v2: faltan AI/AD | Garantizar triggers idempotentemente |
| Base v2 → v9 y auditar `FALTA` | ledger `-1`, balance `0` | balance `-1` |
| Base v2 → v9 y reabrir auditoría | Se inserta compensación, balance no cambia | Balance vuelve a 0 y coincide con ledger |
| Base v2 → v9, índices | Faltan índices de asignaciones/vecinos/fecha | Mismos índices que `_createDB` |

Evidencia: `probe_legacy_triggers_test.dart`.

## 2. Consolidación v2 con duplicados

| Escenario | Estado actual | Qué debería pasar |
|---|---|---|
| Keeper pendiente + duplicado decidido (vecinos distintos) | Decisión movida; status degradado si queda pendiente | Correcto |
| Mismo vecino, keeper pendiente + duplicado `PRESENTE` sustituto | Se copia `PRESENTE`, pero `is_substitute=0`, perfil `ACTIVE` | Copiar flags/perfil del duplicado |
| Mismo vecino, ambos `PRESENTE` con ledger `+1` | Dos ledger `+1`, una asignación, neto `+2` | Un solo impacto o abortar |
| Mismo vecino, ambos `FALTA` con ledger `-1` | Dos ledger `-1`, neto `-2` | Un solo impacto o abortar |
| Decisiones `PRESENTE` vs `FALTA` | Aborta con `StateError`, rollback a v2 | Abortar, pero con mensaje de dominio y ruta de recuperación |
| Reabrir y re-auditar refuerzo migrado | No se inserta recompensa (`net=0`) | Recompensa `+1` conservada |

Evidencia: `probe_v2_substitute_metadata_test.dart`, `probe_v2_ledger_double_test.dart`, `test/database/v2_migration_test.dart`.

## 3. Restore de backups legacy

| Escenario | Estado actual | Qué debería pasar |
|---|---|---|
| Backup v8 con dos excepciones idénticas | `Left`: `UNIQUE constraint failed` | Normalizar y restaurar con una fila |
| Backup v8 con global + específica | `Right`; conserva ambas | Conservar solo la global |
| Backup v8 sin claves de notificación | Inserta defaults | Correcto |
| Backup v8 sin `display_order` | Backfill desde plantilla | Correcto |
| Backup con schema 10 | Rechazado antes de tocar datos | Correcto |
| Safety backup en el mismo instante | Archivo con sufijo, no pisa | Correcto |
| Backup con `AUDITADO + PENDIENTE` legacy | No se probó; el restore no reconcilia | Debería aplicar la misma política que v9 |

Evidencia: `probe_restore_v8_exceptions_test.dart`, `test/integration/v6_product_decisions_integration_test.dart`.

## 4. Paginación de pendientes

| Escenario | Estado actual | Qué debería pasar |
|---|---|---|
| 260 pendientes, sin carreras | 100 + 100 + 60 en 3 páginas | Correcto |
| `loadDashboard` termina durante página 1 | La lista se reduce a 7; al pulsar cargar más se recupera desde offset 7 | La hoja no debería perder la página ya cargada |
| `loadDashboard` termina durante página 2 | 27 visibles de 120; 93 saltadas | Conservar 120 y sin huecos |
| Error de red/DB en página 2 | `_loading` vuelve a false y se puede reintentar | Aceptable; falta mostrar error dentro de la hoja |
| Cambio de total entre páginas | Offset puede saltar filas si el total baja | Usar cursor o recalcular |

Evidencia: `probe_pending_race_test.dart`, `test/widget/pending_audits_sheet_test.dart`.

## 5. Recordatorios y fronteras temporales

| Escenario | Estado actual | Qué debería pasar |
|---|---|---|
| Turno `00:00–04:00`, aviso 20:00 | Sin aviso | Correcto |
| Turno auditado `20:00–00:00` | Sin aviso | Correcto |
| Turno planificado `20:00–00:00` | Aviso 20:00 con nombres | Correcto |
| Turno en curso `18:00–22:00` a las 20:00 | Se incluye | Decidir producto; hoy se considera “de esta noche” |
| Turno de ayer `23:30–23:00` que termina hoy a las 23:00 | No se incluye en el aviso de hoy (`_isSameDay` usa fecha de inicio) | Decidir si un turno en curso de ayer debe aparecer |
| `endsAt == at` exacto | Excluido (`isAfter` estricto) | Correcto |
| Hora configurada `00:30` | Se evalúa como 00:30 del día | Comportamiento raro pero coherente |

Evidencia: `test/features/notifications/reminder_schedule_test.dart`, sondas de la tercera auditoría.

## 6. Lo que sigue sin probarse

- Notificación visual real en Windows/Android/iOS.
- Migraciones v1, v3, v4, v6 y v7 completas (solo hay fixtures v2, v5, v8→v9).
- Restore desde Google Drive con archivo corrupto o red interrumpida.
- Concurrencia real de dos ventanas sobre la misma base.
- Backups v8 con `AUDITADO + PENDIENTE` u otras invariantes legacy.
- Rendimiento de las consultas en bases migradas sin índices (medido solo por ausencia de objetos).
