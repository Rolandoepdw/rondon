# Cobertura de pruebas · segunda auditoría

## Inventario (79 tests)

| Archivo | Tests | Qué cubre |
|---|---:|---|
| `test/core/services/google_drive_service_test.dart` | 1 | Drive no configurado. |
| `test/database/app_database_path_test.dart` | 1 | Ruta de escritorio sin `.dart_tool`. |
| `test/database/v6_migration_test.dart` | 1 | v5→v8 snapshot/log/settings. |
| `test/features/messaging/.../build_reminder_message_test.dart` | 2 | Mensajes individual/broadcast. |
| `test/features/notifications/reminder_schedule_test.dart` | 4 | Recordatorios, IDs estables, desactivación. |
| `test/features/shifts/.../audit_shift_attendance_test.dart` | 1 | Delegación del use case. |
| `test/features/shifts/.../execute_substitution_test.dart` | 1 | Delegación. |
| `test/features/shifts/.../generate_cycle_schedule_test.dart` | 6 | Planner, descanso, deuda, activos, mismo día, rotación. |
| `test/features/shifts/.../get_replacement_candidates_test.dart` | 4 | Exclusión, deuda, descanso, género. |
| `test/features/shifts/presentation/shifts_state_test.dart` | 2 | `copyWith`/replacement ID. |
| `test/integration/assignment_change_integration_test.dart` | 17 | Swap/move/add/remove, overrides, mismo día, pasado, género, under-quota, sobrecupo, refuerzos. |
| `test/integration/audit_regression_integration_test.dart` | 3 | Parcial, antes de fin, reversión falta→presente. |
| `test/integration/catalog_management_integration_test.dart` | 2 | Cuadrillas y plantillas inactivas. |
| `test/integration/database_seeder_integration_test.dart` | 4 | Escenarios, conteos, empty. |
| `test/integration/ledger_regression_integration_test.dart` | 2 | Balance no se pisa; trigger update. |
| `test/integration/neighbor_ledger_flow_integration_test.dart` | 1 | Alta, ledger, trigger, FK. |
| `test/integration/reminder_coordinator_integration_test.dart` | 2 | Programa hoy/pendientes; master off. |
| `test/integration/schedule_invariants_integration_test.dart` | 2 | Cupo/descanso/género y no duplicar. |
| `test/integration/shift_lifecycle_flow_integration_test.dart` | 1 | Seed, turno, auditoría. |
| `test/integration/substitution_and_audit_integration_test.dart` | 5 | Sustitución, recompensa, descanso, mínimo, refuerzo, under-quota. |
| `test/integration/v6_product_decisions_integration_test.dart` | 10 | Snapshot, reopen, delete, change log, excepción, backup, rest, baja. |
| `test/integration/v7_integrity_integration_test.dart` | 4 | Delete con historial, baja, excepción cleanup. |
| `test/widget/product_pages_test.dart` | 2 | Change log y excepciones (happy path). |
| `test/widget/shift_editor_flow_test.dart` | 1 | Abrir editor y swap picker. |

## Lo que la suite ya protege bien

- Los P0 de la primera auditoría: mismo día, balance, sustitución bajo mínimo, auditoría parcial, reversión, ventana de auditoría, snapshot, under-quota, add a déficit.
- Reglas duras: género, pasado por fecha, mismo día, audited, refuerzos.
- Historial: snapshot tras cambio de plantilla, reopen, delete, logs filtrables (con IDs vivos).
- Migración v5→v8 (aunque con fixture incompleto).
- Backup/restore actual (v8) idempotente.
- Baja de vecinos y excepción cleanup en casos felices.
- Planner con datos reales.

## Huecos que explican los hallazgos

### 1. No hay tests de “hoy ya terminó”

Todos los tests de pasado usan fechas de días anteriores. No hay un caso con `now` a las 10:00 y un turno 00:00–04:00 del mismo día. Por eso S-01 pasa desapercibido en `executeSubstitution`, `changeAssignment`, `deleteShift` y `setNeighborActive`.

**Añadir:** un helper `seedEndedToday()` y tests con reloj fijo en los cuatro repos.

### 2. No hay tests de excepción sobre fecha pasada

`v7_integrity` prueba excepción futura y auditada; no prueba ayer ni hoy en curso.

**Añadir:** preview/create para ayer, hoy en curso, hoy terminado, mañana; esperar bloqueo en los tres primeros.

### 3. No hay tests de historial con `shift_id` nulo

`v7_integrity` verifica que la fila queda con `shift_id = NULL` en SQL, pero no que `getChangeLog` la lea. `product_pages_test` inserta un log con shift vivo.

**Añadir:** `getChangeLog` tras `deleteShift`; `ScheduleChangeLogEntry.fromMap` con `shift_id: null`; `ChangeLogPage` con `DELETE_SHIFT`.

### 4. El test de recordatorios fija el bug

`reminder_schedule_test.dart` espera 3 requests (1 matutino + 2 nocturnos). No compara con la ventana de 7 días de D-030. Si el producto quería 1 matutino, el test es correcto; si quería 7, el test consolida el bug.

**Añadir/ajustar:** 7 días → 7 matutinos + 7 nocturnos, o documentar explícitamente que el matutino es solo de hoy.

### 5. No hay test de backup antiguo

El test de backup crea y restaura el mismo esquema v8. No prueba v6/v7 sin claves de notificación.

**Añadir:** backup sintético v7 sin las tres claves; tras restore, `setNotificationsEnabled(false)` debe persistir o devolver `Left`.

### 6. El test de ruta no aísla `APPDATA`

`app_database_path_test` llama `resolveDefaultDatabasePath` y puede crear/copiar en el `APPDATA` real. No hay inyección de entorno.

**Añadir:** `resolveDesktopPath(base)` puro o variable de entorno override; test con temp.

### 7. Faltan migraciones v1-v4/v6/v7

Solo hay v5. S-09 (v2→v3) no se prueba.

**Añadir:** fixtures v1, v2 con duplicados, v3, v4, v6, v7; verificar asignaciones/ledger/status.

### 8. No hay tests de concurrencia de generación

Tokens de dashboard/rango están cubiertos, pero `generateShiftsRange` no.

**Añadir:** dos llamadas concurrentes; una sola debe aplicar o la segunda debe ser no-op.

### 9. No hay tests de refresco cruzado

Baja de vecino/excepción no prueban que se actualicen `ShiftsCubit`, calendario y recordatorios.

**Añadir:** fake coordinator y cubits; verificar llamadas.

### 10. Tests de use case pass-through

`audit_shift_attendance_test` y `execute_substitution_test` siguen siendo delegación. No molestan, pero no aportan.

**Añadir:** un caso de comportamiento real o eliminarlos.

## Tests de regresión propuestos

### Bloque A · S-01

1. `executeSubstitution` en turno de hoy terminado → `Left`.
2. `changeAssignment` add/remove/move/swap en turno de hoy terminado → `pastShiftLocked`.
3. `deleteShift` en turno de hoy terminado → `Left`.
4. `setNeighborActive(false)` con turno de hoy terminado → `Left`, asignación intacta.
5. `previewCleanup` ayer/hoy en curso → `canApply == false`.
6. `previewCleanup` mañana → `canApply == true`.
7. UI: Home/Calendario no muestran Ajustar para terminado.

### Bloque B · S-02

8. `getChangeLog` después de `deleteShift` → `Right` y contiene `DELETE_SHIFT`.
9. `ScheduleChangeLogEntry.fromMap` con `shift_id: null`.
10. `ChangeLogPage` renderiza `DELETE_SHIFT`.
11. `getChangeLog(shiftId:)` tras borrado (si se decide soportarlo).

### Bloque C · S-03

12. 1000 turnos: `loadDashboard` bajo umbral.
13. Contador de consultas: no debe ser 2N.
14. `ReminderCoordinator.reschedule` no recorre auditorías cerradas.
15. Arranque no espera reschedule (widget/integration).

### Bloque D · S-04/S-05/S-06

16. Restore backup v7 sin claves.
17. `setNotificationsEnabled(false)` persiste (o `Left` si falta fila).
18. 7 días → 7 matutinos.
19. Baja/excepción → `scheduleAll` recibe lista actual.
20. Baja/excepción → `ShiftsCubit`/`loadRange` refrescan.

### Bloque E · P2/P3

21. 600 logs → paginación/total.
22. snapshot displayOrder.
23. migración v2 con duplicados.
24. test de ruta con temp.
25. excepción global + específica.
26. delete turno con PRESENTE sin ledger.
27. baja con AUDITADO + PENDIENTE legacy.
28. doble generación concurrente.

## Cómo convertir las sondas en tests

Las sondas de `tools/probes/` son tests de `flutter_test` con `AuditHarness` temporal. Para integrarlas:

1. Copiar el caso a `test/regression/`.
2. Mantener `AppDatabase.databasePathOverride` con un temp.
3. Cambiar `print` por `expect`.
4. Añadir a la matriz de `05_CASOS_EXTREMOS.md`.
5. No dejar `print` en CI.

## Conclusión

La suite base subió de 39 a 79 tests y cubre muy bien las correcciones de la primera auditoría. **Sigue fallando en las fronteras**: tiempo real, historial tras borrado, backups antiguos, ventana de recordatorios y refresco cruzado. Los 79 tests verdes no son suficientes para afirmar que esos flujos están cerrados.
