# Cobertura de pruebas

## Inventario actual

| Archivo | Tests | Qué cubre realmente |
|---|---:|---|
| `test/features/messaging/.../build_reminder_message_test.dart` | 2 | Texto individual y broadcast. |
| `test/features/shifts/.../audit_shift_attendance_test.dart` | 1 | Solo que el use case delega al repositorio. |
| `test/features/shifts/.../execute_substitution_test.dart` | 1 | Solo delegación. |
| `test/features/shifts/.../generate_cycle_schedule_test.dart` | 6 | Guardado, descanso desde turnos previos, deuda, mínimo de activos, no duplicar mismo día, rotación de cuadrillas. |
| `test/features/shifts/.../get_replacement_candidates_test.dart` | 4 | Excluye al original, prioriza deuda, excluye descanso, excluye hombre de `FEMALE_ONLY`. |
| `../../../test/integration/assignment_change_integration_test.dart` | 12 | Swap, override, mismo día, auditado, add, inactivo, under-quota, sobrecupo, remove, move, move a lleno, swap de refuerzo. |
| `../../../test/integration/catalog_management_integration_test.dart` | 2 | Editar cuadrilla, plantilla inactiva visible. |
| `../../../test/integration/database_seeder_integration_test.dart` | 3 | Conteos de `demoFull`, escenarios de borde, `empty` limpia. |
| `../../../test/integration/neighbor_ledger_flow_integration_test.dart` | 1 | Crear vecino, ledger insert, trigger, historial, FK restrict. |
| `../../../test/integration/schedule_invariants_integration_test.dart` | 2 | Invariantes de cupo/descanso/género y no duplicar al regenerar. |
| `../../../test/integration/shift_lifecycle_flow_integration_test.dart` | 1 | Sembrar, crear turno, auditar falta, balance. |
| `../../../test/integration/substitution_and_audit_integration_test.dart` | 3 | Sustitución + recompensa, descanso, vacante/under-quota. |
| `../../../test/widget/shift_editor_flow_test.dart` | 1 | Abrir editor y llegar al selector de swap. |
| **Total** | **39** | |

## Lo que está bien

- Hay integración con SQLite real, no solo mocks.
- `assignment_change_integration_test.dart` es el test más valioso del proyecto: cubre swaps, overrides, auditados, add/move/remove, refuerzos y cupo.
- `schedule_invariants_integration_test.dart` verifica propiedades del planner sobre datos reales.
- `substitution_and_audit_integration_test.dart` protege la idempotencia de la recompensa al refuerzo.
- El test de widget asegura que el editor al menos se abre y navega.

## Problemas estructurales de la suite

### 1. La base de datos es la de la app

`test/support/db_harness.dart:12-17` borra `getDatabasesPath()/rondon.db`, que en escritorio es la misma que usa la app. `../../../dart_test.yaml` fija `concurrency: 1` precisamente por eso. Consecuencias:

- Ejecutar tests con la app abierta falla (25 OK / 14 fallos en esta revisión).
- Si el borrado falla, los tests pueden operar sobre datos reales.
- No se pueden paralelizar tests.
- Un test que falle a mitad puede dejar la base en un estado sucio para el siguiente.

**Fix:** inyectar la ruta de `AppDatabase` y usar un directorio temporal por archivo de test, o `inMemoryDatabasePath` con el esquema aplicado. Nunca usar la ruta de producción en tests.

### 2. Los tests de use case son pass-through

`audit_shift_attendance_test.dart` y `execute_substitution_test.dart` no prueban reglas; solo que se llama al repositorio. No habrían detectado R-03, R-05, R-06 ni R-09.

**Fix:** tests de comportamiento con un fake/sqlite; los mocks quedan para cubits.

### 3. No hay tests de migraciones

No se abre una base v1, v2 o v3. R-26 (migración rota y pérdida de asignaciones) pasa desapercibido.

**Fix:** fixtures de esquema por versión y tests de `onUpgrade`.

### 4. No hay tests de triggers UPDATE/DELETE

`neighbor_ledger_flow_integration_test.dart` prueba INSERT y el RESTRICT, pero no `UPDATE balance_ledger_records` ni `DELETE`. R-27 no se detecta.

**Fix:** tests de trigger para insert/update/delete, incluido cambio de `neighbor_id`.

### 5. No hay tests de concurrencia de estado

R-18 (emit tras close) y R-19 (respuesta vieja pisa nueva) no tienen test. El test de widget es de un solo hilo y no fuerza latencia.

**Fix:** tests de cubit con `Completer` y `Mock` lentos; cerrar el cubit a mitad.

### 6. Los tests de semilla validan conteos, no coherencia

`database_seeder_integration_test.dart` cuenta filas, pero no verifica que el status coincida con la cobertura, que los balances coincidan con el ledger ni que no haya dobles reservas. Por eso la semilla `demoFull` pasa con un turno `DEFICIT_OPERATIVO` que está 3/3.

**Fix:** ejecutar `tools/probes/invariant_audit_test.dart` o el SQL de invariantes contra cada escenario.

### 7. Dependencia del reloj real

El test de widget siembra con `DateTime.now()` y busca el turno de hoy. Si corre cerca de medianoche, puede fallar. `schedule_invariants` usa un ancla fija y está mejor.

**Fix:** inyectar un `Clock`/`DateTime Function()` en los use cases y en la UI.

### 8. No hay tests de escritorio/Windows

El bug de ruta (R-04) no se detecta porque los tests usan `getDatabasesPath()` de ffi, que en el repo coincide con `.dart_tool`. No hay smoke test de una build Windows.

**Fix:** test de resolución de ruta por plataforma y un smoke test de arranque.

## Matriz de cobertura frente a hallazgos

| Hallazgo | ¿Test actual? | Test propuesto |
|---|---|---|
| R-01 mismo día oculto | No | Blanda antes de dura; override no aplica. |
| R-02 balance pisado | No | Editar tras ledger; verificar suma. |
| R-03 sustitución bajo mínimo | No | Activo→apoyo con `allow=0`. |
| R-04 BD real | Parcial (el test lo sufre) | Ruta inyectada/temporal; suite con app abierta. |
| R-05 auditoría parcial | No | Mapa incompleto → `Left`. |
| R-06 reversión ledger | No | Falta→presente y presente→falta. |
| R-07 auditoría prematura | No | Reloj inyectado; antes de `ends_at`. |
| R-08 plantilla reescribe historia | No | Editar cupo/género y leer turno auditado. |
| R-09 under-quota manual | No | Matriz 0/1 × remove/move/swap/add. |
| R-10 add a déficit | No | Add a 1/3 sin override. |
| R-11 solapamiento nocturno | No | 22–02 + 00–04 con `minDays=0`. |
| R-12 pendientes >45 días | No | Turno a -60 en dashboard. |
| R-13 status vs cobertura | No | Invariante en cada semilla. |
| R-14 género blando | No | Paridad planner/sustitución/editor. |
| R-15 pasado sin penalización | No | Remove en pasado; ledger vacío. |
| R-16 refuerzo→refuerzo | No | No debe crear `-1`. |
| R-17 candidatos compartidos | No | Dos hojas concurrentes. |
| R-18 emit tras close | No | Cerrar durante carga. |
| R-19 carrera de rango | No | Respuestas invertidas. |
| R-20 default presente | No | Guardar sin decidir. |
| R-21 sin reapertura | No | Flujo completo. |
| R-22 borrar vecino | Parcial (FK) | UI con historial. |
| R-23 notificaciones | No | Scheduler/permisos. |
| R-24 N+1 | No | Test de rendimiento con umbral. |
| R-25 seed atómico | No | Fallo a mitad. |
| R-26 migraciones | No | v1/v2/v3. |
| R-27 trigger update | No | Cambio de `neighbor_id`. |
| R-28 UTC/local | No | `TZ` distinta. |
| R-29 swap inactivo | No | Swap con inactivo. |
| R-30 cupo inconsistente | Parcial | Add/move sobrecupo. |
| R-31 errores silenciados | No | Repo devuelve `Left`. |
| R-32 ficha vecino | No | Cuadrilla/ledger/error. |
| R-33 ajustes | No | Fallo de escritura + seed. |
| R-34 calendario | No | Cambio de mes. |
| R-35 pasado editable | No | Editar turno pasado. |

## Tests de regresión propuestos (orden de implementación)

### Bloque A · Núcleo contable y reglas duras

1. `assignment_change`: mismo día oculto por descanso; override no debe aplicar.
2. `neighbor_repository`: editar tras ledger no cambia balance.
3. `execute_substitution`: activo→apoyo no puede dejar bajo mínimo con `allow_under_quota=0`.
4. `audit_shift_attendance`: mapa parcial → `Left`; turno sigue no auditado.
5. `audit_shift_attendance`: falta→presente revierte el ledger; presente→falta lo aplica.
6. `audit_shift_attendance`: reloj inyectado; no auditar antes de `ends_at`.
7. `changeAssignment`: `allow_under_quota` 0 vs 1 cambia la decisión.
8. `changeAssignment`: add a 1/3 no requiere excepción.

### Bloque B · Integridad de datos e históricos

9. `shift_template`: editar cupo/nombre/género no cambia turnos auditados.
10. `database`: trigger update de ledger ajusta ambos vecinos.
11. `database`: migración v1→v2, v2→v3, v3→v4.
12. `database_seeder`: invariantes de status/balance/doble reserva en cada escenario.
13. `database`: `created_at` se interpreta como UTC y se muestra local.
14. `shift_repository`: swap con inactivo bloqueado.

### Bloque C · Estado y UI

15. `shifts_cubit`: dos `loadRange` en orden inverso; gana la última petición.
16. `shift_editor_cubit`: cerrar durante carga no lanza.
17. `replacement`: dos hojas no comparten candidatos; `replacementShiftId` correcto.
18. `audit_page`: no se puede guardar sin decidir a todos.
19. `calendar_page`: cambiar de mes actualiza el día seleccionado.
20. `settings_page`: fallo de escritura no actualiza el valor mostrado.

### Bloque D · Producto/rendimiento

21. Planner: solapamiento nocturno con `minDays=0`.
22. Planner: 365 días bajo un umbral de tiempo/consultas.
23. Dashboard: pendientes >45 días visibles/contadas.
24. Export/import (cuando exista).

## Cómo convertir las sondas en tests permanentes

Las sondas de `tools/probes` están escritas como tests de `flutter_test` y usan `ReviewHarness`. Para integrarlas:

1. Mover los casos que deban ser permanentes a `test/regression/`.
2. Reemplazar `ReviewHarness` por el harness definitivo (ruta temporal inyectada).
3. Convertir los `print` en `expect`.
4. Mantener `invariant_audit_test.dart` como test de propiedades de las semillas.
5. No mantener los `print` en CI; usar `expect` con mensajes.

## Conclusión

La suite actual es una buena base de integración, pero **no cubre los caminos que más duelen**: balance materializado, auditoría parcial/reversión, reglas de cobertura, migraciones, concurrencia y path de escritorio. Los 39 tests dan una falsa sensación de seguridad porque los bugs P0 viven precisamente en los huecos entre ellos.
