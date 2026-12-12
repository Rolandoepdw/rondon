# Cobertura de pruebas

## Línea base

```text
flutter test --no-pub -> 91 tests, All tests passed!
flutter analyze --no-pub -> No issues found!
```

La suite tiene 27 archivos y 91 tests. La distribución observada es:

| Archivo | Tests |
|---|---:|
| `test/integration/assignment_change_integration_test.dart` | 17 |
| `test/integration/v6_product_decisions_integration_test.dart` | 11 |
| `test/integration/v7_integrity_integration_test.dart` | 8 |
| `test/features/shifts/domain/usecases/generate_cycle_schedule_test.dart` | 6 |
| `test/integration/temporal_boundary_integration_test.dart` | 5 |
| `test/integration/substitution_and_audit_integration_test.dart` | 5 |
| `test/features/notifications/reminder_schedule_test.dart` | 4 |
| `test/features/shifts/domain/usecases/get_replacement_candidates_test.dart` | 4 |
| `test/integration/database_seeder_integration_test.dart` | 4 |
| `test/integration/audit_regression_integration_test.dart` | 3 |
| `test/features/messaging/domain/usecases/build_reminder_message_test.dart` | 2 |
| `test/features/shifts/presentation/shifts_state_test.dart` | 2 |
| `test/integration/catalog_management_integration_test.dart` | 2 |
| `test/integration/ledger_regression_integration_test.dart` | 2 |
| `test/integration/reminder_coordinator_integration_test.dart` | 2 |
| `test/integration/schedule_invariants_integration_test.dart` | 2 |
| `test/widget/product_pages_test.dart` | 2 |
| Resto (11 archivos con 1 test) | 11 |

## Qué está bien cubierto

- Contabilidad y ledger: `ledger_regression`, `neighbor_ledger_flow`, `assignment_change`.
- Sustitución y auditoría: `substitution_and_audit`, `audit_regression`, `audit_shift_attendance`.
- Frontera temporal: `temporal_boundary_integration_test.dart` cubre turno de hoy terminado, en curso y excepción futura.
- Migraciones v2 y v6: `v2_migration_test.dart`, `v6_migration_test.dart`.
- Backup y restore: `test/core/services/backup_service_test.dart` (claves v8, restore).
- Recordatorios: 7 matutinos + nocturnos, IDs estables, desactivación.
- Producto: excepciones, change log, baja de vecino, reapertura.

## Huecos que explican los hallazgos

### 1. La migración v2 no comprueba el invariante de auditoría

`test/database/v2_migration_test.dart` verifica:

```dart
expect(shifts.length, 1);
expect(shifts.single['status'], 'AUDITADO');
expect(assignments.length, 2);
expect(assignments.every((row) => row['scheduled_shift_id'] == 'keep'), true);
expect(ledger.single['scheduled_shift_id'], 'keep');
```

No consulta:

```sql
SELECT ... FROM scheduled_shifts s
JOIN shift_assignments a ON a.scheduled_shift_id = s.id
WHERE s.status = 'AUDITADO' AND a.attendance_status = 'PENDIENTE';
```

Por eso T-01 pasa en verde. Falta también el caso “mismo vecino en ambos turnos”.

### 2. El test de recordatorios fija un turno nocturno por día

`test/features/notifications/reminder_schedule_test.dart` crea un turno `20:00–00:00` para cada día. No hay:

- turno `00:00–04:00`,
- turno auditado,
- día con varios turnos de distinta hora,
- verificación de que un aviso nocturno se cancela tras auditar.

### 3. No hay test de la hoja “Ver todas”

`test/widget/product_pages_test.dart` cubre change log y excepciones, no el modal de pendientes. No hay un caso con 201+ pendientes que compare el total del dashboard con las filas alcanzables.

### 4. `addException` no tiene test de fecha pasada

`v6_product_decisions_integration_test.dart` usa `addException` para preparar escenarios futuros. `v7_integrity_integration_test.dart` prueba `createExceptionWithCleanup` con fechas pasadas/futuras, pero no `addException`.

### 5. No hay fixture v8 con excepciones solapadas

`v6_migration_test.dart` y `v2_migration_test.dart` no construyen una base v8 con global + plantilla en la misma fecha. La migración v9 no se prueba con ese estado.

### 6. El backup no verifica su propio metadato

`backup_service_test.dart` prueba restauración de claves ausentes, pero no compara `payload['schemaVersion']` con `db.getVersion()`. T-07 pasa desapercibido.

## Sondas de esta revisión

| Sonda | Hallazgo | Resultado |
|---|---|---|
| `probe_v2_migration_audit_test.dart` | T-01 | `audited_with_pending` no vacío |
| `probe_v2_same_neighbor_test.dart` | T-01 | decisión `PRESENTE` perdida; keeper pendiente |
| `probe_reminder_evening_test.dart` | T-02 | aviso para turno terminado y auditado |
| `probe_pending_limit_test.dart` | T-03/T-04 | 200 de 260; resto solo con offset |
| `probe_exception_past_test.dart` | T-05 | `addException` acepta pasado |
| `probe_exception_overlap_test.dart` | T-06 | v9 conserva global + plantilla |
| `probe_backup_collision_test.dart` | T-07 + control | `dbVersion=9`, `payloadSchema=8`; restore no pisa el archivo |

Todas usan el harness temporal y pasan como tests diagnósticos (imprimen, no fallan).

## Tests recomendados para convertir las sondas en regresión

1. `v2_migration_test.dart`: añadir `audited_with_pending` y el caso mismo vecino.
2. `reminder_schedule_test.dart`: añadir escenarios de madrugada, auditado y día mixto.
3. `product_pages_test.dart` o nuevo `pending_audits_page_test.dart`: 201+ pendientes y paginación.
4. `v7_integrity_integration_test.dart`: `addException` con ayer/hoy → `Left`.
5. `v9_migration_test.dart`: v8 con excepciones solapadas → una sola.
6. `backup_service_test.dart`: `schemaVersion == db.getVersion()`.
7. Nuevo `pending_audits_query_test.dart`: 2,000+ turnos y medición de tiempo (T-04).

## Conclusión de cobertura

La suite es fuerte en contabilidad, sustituciones, auditoría y frontera temporal. Los fallos de esta revisión están exactamente en los bordes que la suite no construye: **duplicados legacy, horarios de madrugada, listas truncadas y metadatos de backup**.
