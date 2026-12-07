# 09 â€” Respuesta del agente a la revisiÃ³n externa

La revisiÃ³n de `rondon_doc/revisions/2026-12-06_primera_auditoria/00..08` se hizo sin leer `../../agent`
ni la documentaciÃ³n funcional. Eso produce dos tipos de hallazgos:

1. **Bugs objetivos** que el cÃ³digo muestra por sÃ­ solo.
2. **Decisiones de producto no definidas** que el revisor interpretÃ³ como
   incumplimientos.

Este documento separa ambas cosas. No se descarta ningÃºn hallazgo por venir de
fuera de contexto; se clasifica y se actÃºa.

## Veredicto

La revisiÃ³n es valiosa. La mayorÃ­a de los P0 son reales y varios habrÃ­an
corrompido datos. La crÃ­tica principal es correcta: la suite de 39 tests daba una
sensaciÃ³n de seguridad mayor que la cobertura real.

TambiÃ©n hay matices:

- El revisor asume que el historial debe congelar la plantilla (R-08) y que los
  turnos nocturnos deben compararse por intervalos (R-11). Son riesgos vÃ¡lidos,
  pero exigen una decisiÃ³n de modelo que no estaba en el alcance anterior.
- R-30 (sobrecupo blando en `add`, duro en `move`) no es necesariamente una
  inconsistencia: `move` busca una vacante; `add` puede sobrepoblar con una
  excepciÃ³n explÃ­cita. Se documenta como decisiÃ³n.
- R-09/R-10 eran fallos reales de implementaciÃ³n: la configuraciÃ³n de dÃ©ficit no
  cambiaba la decisiÃ³n y mejorar cobertura exigÃ­a una excepciÃ³n.

## Corregido en este pase

| ID | Estado | Cambio |
| :--- | :--- | :--- |
| R-01 | FIXED | `_checkNeighborAvailability` acumula todas las filas y prioriza la violaciÃ³n dura de mismo dÃ­a sobre la blanda de descanso. |
| R-02 | FIXED | `updateNeighbor` ya no escribe `balance`; el ledger/triggers son la Ãºnica fuente. |
| R-03 | FIXED | `executeSubstitution` calcula cupo y activos resultantes; bloquea si `allow_under_quota = 0`. |
| R-04 | FIXED | La BD de escritorio vive en `%APPDATA%/Rondon` (y equivalentes); tests usan directorio temporal inyectado; migraciÃ³n de la BD legacy. |
| R-05 | FIXED | La auditorÃ­a exige decisiÃ³n para **todas** las asignaciones; rechaza `PENDIENTE` explÃ­cito; no cierra parcial. |
| R-06 | FIXED | Cambiar `FALTA` penalizada a `PRESENTE` inserta un asiento compensatorio `+1`; el caso inverso inserta `-1`. |
| R-07 | FIXED | Solo se audita despuÃ©s de `ends_at` (cruce de medianoche incluido); la UI oculta â€œAuditarâ€ hasta que termina. |
| R-09 | FIXED | `allow_under_quota = 0` hace el dÃ©ficit duro; `= 1` lo permite sin excepciÃ³n. |
| R-10 | FIXED | `add` nunca exige override por seguir bajo cupo; solo avisa si supera cupo. |
| R-12 | FIXED | El dashboard ya no corta pendientes a 45 dÃ­as. |
| R-13 | FIXED | La semilla deriva el estado desde la cobertura real; test de invariante por escenario. |
| R-14 | FIXED | La polÃ­tica de gÃ©nero es dura en planner, sustituciÃ³n y editor. |
| R-15/R-35 | FIXED | Los turnos pasados no se replanifican; deben auditarse. |
| R-16 | FIXED | No se puede sustituir a un refuerzo; UI bloquea la acciÃ³n. |
| R-17 | FIXED | `replacementShiftId` ya no se borra al limpiar candidatos; token de peticiÃ³n contra respuestas fuera de orden. |
| R-18 | FIXED | `ShiftEditorCubit` usa `_safeEmit`/`isClosed`. |
| R-19 | FIXED | `loadRange` y `loadDashboard` usan token de peticiÃ³n. |
| R-20 | FIXED | La auditorÃ­a inicia en `PENDIENTE`; â€œGuardarâ€ estÃ¡ deshabilitado hasta decidir a todos. |
| R-25 | FIXED | `DatabaseSeeder.load` borra e inserta en una sola transacciÃ³n. |
| R-26 | PARTIAL | v1â†’v2 ya no falla por `app_settings`; falta consolidar duplicados v2â†’v3 con asignaciones. |
| R-27 | FIXED | Trigger `UPDATE` ajusta al vecino anterior y al nuevo; migraciÃ³n v5. |
| R-28 | FIXED | `created_at` se interpreta como UTC y se convierte a local. |
| R-29 | FIXED | Un swap rechaza al vecino destino inactivo. |
| R-31 | FIXED | `getReplacementCandidates` propaga `Left`; no confunde error con â€œsin datosâ€. |
| R-33 | FIXED | Ajustes comprueba `Either` y recarga settings tras sembrar/vaciar. |
| R-34 | FIXED | Al cambiar de mes se selecciona el primer dÃ­a del mes visible. |
| R-38 | FIXED | Orden estable en turnos, plantillas y asignaciones. |
| R-39 | FIXED | Las plantillas nuevas reciben `MAX(display_order)+1`. |
| R-43 | PARTIAL | Chip de crÃ©dito y copys corregidos; quedan mÃ¡s detalles de copy. |

## Diferido con motivo

| ID | Motivo |
| :--- | :--- |
| R-08 | Congelar la plantilla en el turno exige decidir â€œsnapshot por turnoâ€ vs â€œversiones de plantillaâ€. Es un cambio de modelo de datos, no un bug local. Queda como P1. |
| R-11 | Comparar intervalos horarios exige modelar `starts_at`/`ends_at` reales y definir la semÃ¡ntica de turnos nocturnos. Queda como P1. |
| R-21 | Reabrir auditorÃ­a con asientos compensatorios es un flujo completo; ya hay base (`ledger` append-only y change log). P1. |
| R-22 | La UI de borrado de vecino debe convertirse en â€œDar de bajaâ€; es UX de producto. P1. |
| R-23 | Notificaciones y `EN_CURSO` requieren decisiÃ³n: implementar scheduler o retirar la promesa. P2. |
| R-24 | N+1 e Ã­ndices: se aÃ±adieron Ã­ndices de ledger; falta batch de consultas. P2. |
| R-26 | ConsolidaciÃ³n de duplicados v2â†’v3: decidir si se conserva el turno con mÃ¡s asignaciones o se fusionan. P1. |
| R-30 | Se mantiene `move` a turno lleno como duro y `add` sobrecupo como blando: son operaciones distintas. Documentado. |
| R-32 | Se corrigiÃ³ `watch` de cuadrillas; falta separar error de ledger vacÃ­o. P2. |
| R-36/R-37 | Se aÃ±adieron tests de regresiÃ³n; siguen faltando migraciones, triggers de update/delete y concurrencia. P1/P2. |
| R-40 | El change log sigue siendo write-only; falta pantalla. P1. |
| R-41 | Festivos, borrado de turno y backup son producto nuevo. P2. |
| R-42 | Recarga a medianoche: pendiente de reloj inyectable/evento de foco. P2. |
| R-44/R-45 | WhatsApp E.164 y mensajes de error de dominio son pulido. P3. |

## Correcciones de interpretaciÃ³n

- **R-08** no es un incumplimiento de una regla documentada: no existÃ­a una regla
  de historial inmutable. Es una decisiÃ³n que ahora se recomienda tomar.
- **R-11** solo es reproducible con `minDays = 0` y plantillas solapadas; la regla
  actual es por dÃ­as. Se acepta como riesgo, no como violaciÃ³n de un contrato
  escrito.
- **R-30** no se unifica porque `move` y `add` tienen intenciones distintas:
  mover busca una vacante; aÃ±adir puede sobrepoblar con excepciÃ³n.
- **R-14** se resolviÃ³ haciendo gÃ©nero duro en todos los caminos, no blando.
- **R-09/R-10** se resolvieron segÃºn la semÃ¡ntica del ajuste: `allow_under_quota`
  decide si el dÃ©ficit es duro o permitido; aÃ±adir nunca empeora cobertura.

## VerificaciÃ³n

- `flutter analyze`: limpio.
- `flutter test`: **55 tests** verdes.
- Suite ejecutada con la app de escritorio abierta: **55/55**, sin tocar la BD
  de producciÃ³n (cada test usa un directorio temporal).
- Nuevos tests: `audit_regression_integration_test.dart`,
  `assignment_change_integration_test.dart` ampliado,
  `ledger_regression_integration_test.dart`, `shifts_state_test.dart`,
  `app_database_path_test.dart`.
- La suite usa una base temporal; no toca la BD de la app.

## PrÃ³ximo paso recomendado

1. R-08 + R-11: decidir y modelar snapshot de plantilla e intervalos horarios.
2. R-21: reapertura de auditorÃ­a con asientos compensatorios.
3. R-22/R-40: â€œDar de bajaâ€ y visor de change log.
4. R-24/R-26: rendimiento y migraciones consolidadas.

---

## ActualizaciÃ³n post-decisiÃ³n â€” v1.2, schema v6

Las decisiones de producto tomadas despuÃ©s de esta respuesta ya estÃ¡n implementadas:

| Punto | Estado | Evidencia |
| :--- | :--- | :--- |
| R-08 Snapshot de plantilla | FIXED | Columnas de snapshot en `scheduled_shifts`; migraciÃ³n v6; lectura desde el snapshot. |
| R-11 Descanso | RESOLVED | `minDays >= 1` en repositorio y UI; valores 0 se normalizan a 1. |
| R-21 Reapertura de auditorÃ­a | FIXED | Asientos compensatorios, reset de `balance_impacted`, motivo y `REOPEN_AUDIT`; re-auditorÃ­a probada. |
| R-22 Dar de baja | FIXED | `setNeighborActive` y acciÃ³n principal â€œDar de bajaâ€/â€œReactivarâ€. |
| R-40 Historial de cambios | FIXED | `getChangeLog` con filtros + `ChangeLogPage`. |
| R-41 Festivos / noches sin ronda | FIXED (P1) | `schedule_exceptions` + planner + pantalla de ajustes. |
| Backup / export / import | FIXED | Snapshot JSON versionado, validado e idempotente. |
| Borrado de turno | FIXED | Permitido solo sin auditorÃ­a ni movimientos de puntos; backup probado en conjunto. |
| Notificaciones / `EN_CURSO` | DEFERRED | Siguiente iteraciÃ³n; ver abajo. |

### QuÃ© significa â€œscheduler realâ€

No es guardar una hora en `app_settings`. Implica que el sistema operativo
ejecute el recordatorio aunque la app estÃ© cerrada o el equipo se haya
reiniciado: permisos de notificaciÃ³n (Android 13+), programaciÃ³n con zona horaria
y DST, canales y alarmas exactas, persistencia tras reinicios, apertura de la
pantalla correcta al pulsar la notificaciÃ³n y pruebas de todo ello. `EN_CURSO`
tampoco debe activarse hasta que exista un ciclo real de apertura/cierre de
turno. Por eso queda fuera del core actual.

### VerificaciÃ³n de esta iteraciÃ³n

- `flutter analyze`: limpio.
- `flutter test`: **67 tests** verdes (incluye migraciÃ³n v5â†’v6).
- Nuevo: `../../../test/integration/v6_product_decisions_integration_test.dart` y
  `../../../test/database/v6_migration_test.dart`.

---

## Actualización v1.3 — schema v8

| Punto | Estado | Evidencia |
| :--- | :--- | :--- |
| Historial al borrar turnos | FIXED | Columnas snapshot en `schedule_change_log`, `shift_id` nullable, `DELETE_SHIFT`; migración v7. |
| Baja de vecino | FIXED | Retira turnos futuros pendientes, registra cada `REMOVE` y recalcula cobertura; bloquea si hay asistencia futura decidida. |
| Excepción con limpieza | FIXED | Preview + borrado transaccional solo de turnos seguros; bloquea auditados/ledger. |
| Notificaciones reales | FIXED | `flutter_local_notifications 22.x` + `timezone`; Windows Toast programado, Android con permisos/receptores, iOS/macOS. |
| `EN_CURSO` | FIXED | Derivado de `startsAt`/`endsAt`; no se persiste ni depende de un job. |
| Backup a archivo | FIXED | Export/import JSON con selector de archivo. |
| Google Drive | FIXED (configurable) | OAuth de app instalada, scope `drive.appdata`, archivo rodante, tokens en almacén seguro, backup al abrir máximo 1/día. |

### Verificación

- `flutter analyze`: limpio.
- `flutter test --no-pub`: **79 tests** verdes.
- Build Windows release correcto; la app arranca con `APPDATA` temporal y crea la BD v8.
- Prueba de scheduler Windows: se programó una notificación y `pendingNotificationRequests` devolvió el ID esperado.

### Limitaciones declaradas

- Google Drive no sincroniza entre dispositivos; es backup/restore.
- Sin `GOOGLE_CLIENT_ID`/`GOOGLE_CLIENT_SECRET` la sección Drive aparece como no configurada.
- Linux no tiene scheduler de notificaciones.
- Windows requiere Modo para desarrolladores para compilar plugins, o los junctions equivalentes en el entorno de build.