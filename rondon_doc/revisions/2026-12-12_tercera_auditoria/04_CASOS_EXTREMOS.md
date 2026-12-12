# Casos extremos y escenarios límite

Esta sección reúne estados que la suite base no construye y que las sondas de la revisión sí reproducen. No todos son fallos: algunos se incluyen como control negativo o como deuda de cobertura.

## 1. v2 con duplicados y estados mezclados

| Escenario | Estado actual | Qué debería pasar |
|---|---|---|
| Keeper `PLANIFICADO` + duplicado `AUDITADO`, vecinos distintos | Keeper `AUDITADO`; asignación del keeper sigue `PENDIENTE` | Keeper auditado solo si no quedan pendientes; si no, planificable para auditarlo |
| Keeper `PLANIFICADO` + duplicado `AUDITADO`, mismo vecino `PRESENTE` | Se borra la asignación del duplicado; keeper queda `PENDIENTE`; ledger +1 se mueve | Conservar la decisión o abortar con aviso |
| Ambos `AUDITADO` con decisiones | Keeper `AUDITADO`; se mueven asignaciones sin colisión | Igual que arriba; comprobar que no haya pendientes |
| Duplicado con ledger y keeper sin asignación | El ledger se mueve al keeper; puede quedar un movimiento sin asignación | Reconciliar o documentar la regla |
| Más de dos duplicados | Se consolidan todos en el primero por `rowid` | Misma política para todos; test con 3+ filas |

Evidencia: `probe_v2_migration_audit_test.dart`, `probe_v2_same_neighbor_test.dart`.

## 2. Recordatorios nocturnos

| Escenario | Estado actual | Qué debería pasar |
|---|---|---|
| Turno `00:00–04:00`, ahora 10:00, aviso 20:00 | Se programa aviso a las 20:00 | Sin aviso: ya terminó |
| Turno `20:00–00:00` auditado | Se programa aviso a las 20:00 | Sin aviso: no hay acción pendiente |
| Día sin turnos | Sin aviso | Correcto |
| Día con turno terminado + turno nocturno | Un aviso con nombres de ambos | Un aviso solo con el turno vigente |
| Turno `18:00–22:00`, aviso 20:00 | Se programa aviso | Decidir producto: ¿es “de esta noche”? Si sí, mantener; si no, filtrar por inicio |
| Turno de madrugada del día siguiente (`00:00–04:00` en D+1) | Aviso en D+1 a las 20:00 | Sin aviso si ya terminó |
| Cambio de hora / DST | `DateTime` local + servicio | No cubierto por tests |

Evidencia: `probe_reminder_evening_test.dart`.

## 3. Pendientes > 200

| Escenario | Estado actual | Qué debería pasar |
|---|---|---|
| 260 pendientes | Lista de 200; total 260 | Poder recorrer las 260 |
| 200 exactas | Lista completa | Correcto |
| 201 pendientes | Una queda oculta | Paginación o carga completa |
| 0 pendientes | Estado vacío | Correcto |
| Pendientes muy antiguas | Quedan al final y se ocultan primero | Deben ser accesibles |

Evidencia: `probe_pending_limit_test.dart`.

## 4. Excepciones legacy

| Escenario | Estado actual | Qué debería pasar |
|---|---|---|
| v8 con global + plantilla en la misma fecha | v9 conserva ambas | Una sola según la regla de alcance |
| `addException` con fecha de ayer | Inserta la excepción; el turno sigue | `Left` y sin fila |
| `createExceptionWithCleanup` con fecha de ayer | `Left`; no borra | Correcto |
| Excepción futura con turno auditado | `Left`; no borra | Correcto |
| Excepción futura con turno pendiente sin decisiones | Borra el turno y escribe change log | Correcto |

Evidencia: `probe_exception_past_test.dart`, `probe_exception_overlap_test.dart`, tests `v7_integrity_integration_test.dart`.

## 5. Backup y restore

| Escenario | Estado actual | Qué debería pasar |
|---|---|---|
| Restaurar el mismo archivo que se acaba de crear | Crea un backup de seguridad nuevo; no lo pisa; restore devuelve `Right` | Correcto (control negativo) |
| Backup v8 sin claves de notificación | `ensureSettingsDefaults` inserta las claves | Correcto |
| Backup v8 sin `display_order` | Backfill desde `shift_templates` | Correcto |
| Backup v8 sin snapshots de change log | Backfill desde `shift_id` | Correcto |
| Backup con `schemaVersion` 8 en app v9 | Se acepta y restaura | El metadato debería decir 9 |

Evidencia: `probe_backup_collision_test.dart`, `test/core/services/backup_service_test.dart`.

## 6. Frontera temporal y estados

| Escenario | Estado actual | Qué debería pasar |
|---|---|---|
| Turno de hoy ya terminado | Aparece en pendientes y se puede auditar | Correcto |
| Turno de hoy en curso | No se puede planificar/borrar; no se audita aún | Correcto |
| Turno futuro | Se puede planificar/ajustar; no auditar | Correcto |
| Turno auditado con pendiente legacy | No se puede auditar de nuevo; la baja queda bloqueada | Debería poder repararse o no generarse |
| Reabrir auditoría | Revierte ledger y deja todo pendiente | Correcto; es la vía de reparación actual |

Evidencia: `test/integration/temporal_boundary_integration_test.dart`, `test/integration/v6_product_decisions_integration_test.dart`.

## 7. Lo que sigue sin probarse

- Notificación visual real en Windows/móvil (la suite prueba el scheduler, no el toast).
- DST y cambios de zona horaria en recordatorios y fronteras.
- Migraciones v1, v3, v4, v6 y v7 completas (solo hay v2 y v5).
- Restore desde Google Drive con archivo corrupto o red interrumpida.
- Concurrencia real de dos ventanas/instancias sobre la misma base.
- Volumen de 10,000+ turnos para medir T-04.
