# 09 — Respuesta del agente a la revisión externa

La revisión de `rondon_doc/revisions/00..08` se hizo sin leer `rondon_doc/agent/`
ni la documentación funcional. Eso produce dos tipos de hallazgos:

1. **Bugs objetivos** que el código muestra por sí solo.
2. **Decisiones de producto no definidas** que el revisor interpretó como
   incumplimientos.

Este documento separa ambas cosas. No se descarta ningún hallazgo por venir de
fuera de contexto; se clasifica y se actúa.

## Veredicto

La revisión es valiosa. La mayoría de los P0 son reales y varios habrían
corrompido datos. La crítica principal es correcta: la suite de 39 tests daba una
sensación de seguridad mayor que la cobertura real.

También hay matices:

- El revisor asume que el historial debe congelar la plantilla (R-08) y que los
  turnos nocturnos deben compararse por intervalos (R-11). Son riesgos válidos,
  pero exigen una decisión de modelo que no estaba en el alcance anterior.
- R-30 (sobrecupo blando en `add`, duro en `move`) no es necesariamente una
  inconsistencia: `move` busca una vacante; `add` puede sobrepoblar con una
  excepción explícita. Se documenta como decisión.
- R-09/R-10 eran fallos reales de implementación: la configuración de déficit no
  cambiaba la decisión y mejorar cobertura exigía una excepción.

## Corregido en este pase

| ID | Estado | Cambio |
| :--- | :--- | :--- |
| R-01 | FIXED | `_checkNeighborAvailability` acumula todas las filas y prioriza la violación dura de mismo día sobre la blanda de descanso. |
| R-02 | FIXED | `updateNeighbor` ya no escribe `balance`; el ledger/triggers son la única fuente. |
| R-03 | FIXED | `executeSubstitution` calcula cupo y activos resultantes; bloquea si `allow_under_quota = 0`. |
| R-04 | FIXED | La BD de escritorio vive en `%APPDATA%/Rondon` (y equivalentes); tests usan directorio temporal inyectado; migración de la BD legacy. |
| R-05 | FIXED | La auditoría exige decisión para **todas** las asignaciones; rechaza `PENDIENTE` explícito; no cierra parcial. |
| R-06 | FIXED | Cambiar `FALTA` penalizada a `PRESENTE` inserta un asiento compensatorio `+1`; el caso inverso inserta `-1`. |
| R-07 | FIXED | Solo se audita después de `ends_at` (cruce de medianoche incluido); la UI oculta “Auditar” hasta que termina. |
| R-09 | FIXED | `allow_under_quota = 0` hace el déficit duro; `= 1` lo permite sin excepción. |
| R-10 | FIXED | `add` nunca exige override por seguir bajo cupo; solo avisa si supera cupo. |
| R-12 | FIXED | El dashboard ya no corta pendientes a 45 días. |
| R-13 | FIXED | La semilla deriva el estado desde la cobertura real; test de invariante por escenario. |
| R-14 | FIXED | La política de género es dura en planner, sustitución y editor. |
| R-15/R-35 | FIXED | Los turnos pasados no se replanifican; deben auditarse. |
| R-16 | FIXED | No se puede sustituir a un refuerzo; UI bloquea la acción. |
| R-17 | FIXED | `replacementShiftId` ya no se borra al limpiar candidatos; token de petición contra respuestas fuera de orden. |
| R-18 | FIXED | `ShiftEditorCubit` usa `_safeEmit`/`isClosed`. |
| R-19 | FIXED | `loadRange` y `loadDashboard` usan token de petición. |
| R-20 | FIXED | La auditoría inicia en `PENDIENTE`; “Guardar” está deshabilitado hasta decidir a todos. |
| R-25 | FIXED | `DatabaseSeeder.load` borra e inserta en una sola transacción. |
| R-26 | PARTIAL | v1→v2 ya no falla por `app_settings`; falta consolidar duplicados v2→v3 con asignaciones. |
| R-27 | FIXED | Trigger `UPDATE` ajusta al vecino anterior y al nuevo; migración v5. |
| R-28 | FIXED | `created_at` se interpreta como UTC y se convierte a local. |
| R-29 | FIXED | Un swap rechaza al vecino destino inactivo. |
| R-31 | FIXED | `getReplacementCandidates` propaga `Left`; no confunde error con “sin datos”. |
| R-33 | FIXED | Ajustes comprueba `Either` y recarga settings tras sembrar/vaciar. |
| R-34 | FIXED | Al cambiar de mes se selecciona el primer día del mes visible. |
| R-38 | FIXED | Orden estable en turnos, plantillas y asignaciones. |
| R-39 | FIXED | Las plantillas nuevas reciben `MAX(display_order)+1`. |
| R-43 | PARTIAL | Chip de crédito y copys corregidos; quedan más detalles de copy. |

## Diferido con motivo

| ID | Motivo |
| :--- | :--- |
| R-08 | Congelar la plantilla en el turno exige decidir “snapshot por turno” vs “versiones de plantilla”. Es un cambio de modelo de datos, no un bug local. Queda como P1. |
| R-11 | Comparar intervalos horarios exige modelar `starts_at`/`ends_at` reales y definir la semántica de turnos nocturnos. Queda como P1. |
| R-21 | Reabrir auditoría con asientos compensatorios es un flujo completo; ya hay base (`ledger` append-only y change log). P1. |
| R-22 | La UI de borrado de vecino debe convertirse en “Dar de baja”; es UX de producto. P1. |
| R-23 | Notificaciones y `EN_CURSO` requieren decisión: implementar scheduler o retirar la promesa. P2. |
| R-24 | N+1 e índices: se añadieron índices de ledger; falta batch de consultas. P2. |
| R-26 | Consolidación de duplicados v2→v3: decidir si se conserva el turno con más asignaciones o se fusionan. P1. |
| R-30 | Se mantiene `move` a turno lleno como duro y `add` sobrecupo como blando: son operaciones distintas. Documentado. |
| R-32 | Se corrigió `watch` de cuadrillas; falta separar error de ledger vacío. P2. |
| R-36/R-37 | Se añadieron tests de regresión; siguen faltando migraciones, triggers de update/delete y concurrencia. P1/P2. |
| R-40 | El change log sigue siendo write-only; falta pantalla. P1. |
| R-41 | Festivos, borrado de turno y backup son producto nuevo. P2. |
| R-42 | Recarga a medianoche: pendiente de reloj inyectable/evento de foco. P2. |
| R-44/R-45 | WhatsApp E.164 y mensajes de error de dominio son pulido. P3. |

## Correcciones de interpretación

- **R-08** no es un incumplimiento de una regla documentada: no existía una regla
  de historial inmutable. Es una decisión que ahora se recomienda tomar.
- **R-11** solo es reproducible con `minDays = 0` y plantillas solapadas; la regla
  actual es por días. Se acepta como riesgo, no como violación de un contrato
  escrito.
- **R-30** no se unifica porque `move` y `add` tienen intenciones distintas:
  mover busca una vacante; añadir puede sobrepoblar con excepción.
- **R-14** se resolvió haciendo género duro en todos los caminos, no blando.
- **R-09/R-10** se resolvieron según la semántica del ajuste: `allow_under_quota`
  decide si el déficit es duro o permitido; añadir nunca empeora cobertura.

## Verificación

- `flutter analyze`: limpio.
- `flutter test`: **55 tests** verdes.
- Suite ejecutada con la app de escritorio abierta: **55/55**, sin tocar la BD
  de producción (cada test usa un directorio temporal).
- Nuevos tests: `audit_regression_integration_test.dart`,
  `assignment_change_integration_test.dart` ampliado,
  `ledger_regression_integration_test.dart`, `shifts_state_test.dart`,
  `app_database_path_test.dart`.
- La suite usa una base temporal; no toca la BD de la app.

## Próximo paso recomendado

1. R-08 + R-11: decidir y modelar snapshot de plantilla e intervalos horarios.
2. R-21: reapertura de auditoría con asientos compensatorios.
3. R-22/R-40: “Dar de baja” y visor de change log.
4. R-24/R-26: rendimiento y migraciones consolidadas.
