# Hallazgos altos (P1)

---

## R-11 · El planner permite solapamientos nocturnos cuando el descanso mínimo es 0

**Severidad:** P1 · Alto  
**Ubicación:** `lib/features/shifts/domain/services/schedule_planner.dart:328-339` (`_passesRest`) y `44-123` (bucle de fechas). La regla usa diferencia de días de calendario, no intervalos horarios.

### Síntoma

Con `min_days_between_shifts = 0`, dos turnos en días consecutivos se consideran válidos (`abs(diff) > 0`). Si uno es nocturno y el otro empieza de madrugada, pueden solaparse en el tiempo. Ejemplo: 2026-11-01 22:00–02:00 y 2026-11-02 00:00–04:00. La persona trabaja de 22:00 a 02:00 y de 00:00 a 04:00; el planner la asigna a ambos.

### Evidencia

```text
OVERLAP [2026-11-01:night:[n1], 2026-11-02:dawn:[n1]]
```

Reproducción: `probe_more_findings_test.dart` → “planner allows overlapping overnight shifts with minDays=0”. Se usan claves existentes para que el planner solo genere `night` el día 1 y `dawn` el día 2, mostrando que el hueco de 20 horas no se evalúa.

### Impacto

- Solapamiento real de guardias.
- El modelo de “un turno por día” no cubre la noche que cruza medianoche.
- Con `minDays = 0` (permitido por la UI) es directamente reproducible.
- También afecta a la auditoría (R-07) y a la definición de “turno de hoy”.

### Recomendación

1. Modelar cada plantilla con `starts_at`/`ends_at` reales (o duración y hora de inicio) y comparar intervalos, no solo fechas.
2. Prohibir solapamiento aunque `minDays = 0`: dos turnos cuyos intervalos se cruzan no pueden compartir persona.
3. Definir la fecha del turno: si empieza a las 22:00 y termina a las 02:00, ¿pertenece al día de inicio o al día de fin? Usarlo consistentemente en planner, calendario, dashboard y auditoría.
4. Añadir tests de intervalos: 22–02 + 00–04 (solapan), 22–02 + 04–08 (no solapan), 00–04 + 20–00 (no solapan).

### Test que falta

- Matriz de plantillas nocturnas con `minDays = 0`.
- Turnos que cruzan medianoche en el calendario.
- Descanso expresado en horas, no en días.

---

## R-12 · El dashboard olvida las auditorías de más de 45 días

**Severidad:** P1 · Alto  
**Ubicación:** `lib/features/shifts/presentation/cubit/shifts_cubit.dart:125-181` (`loadDashboard`), en particular `130` (`historyStart = today - 45`) y `132-135`.

### Síntoma

El dashboard consulta solo los últimos 45 días para la lista de auditorías pendientes. Un turno sin auditar de hace 46 días no aparece en “Auditorías pendientes” y no hay forma de llegar a él desde Home; solo desde el calendario, navegando mes a mes. El contador “Todo al día” puede ser falso.

### Evidencia

```text
DASHBOARD-CUTOFF pending=[recent]
```

Se sembraron turnos a -60 y -10 días; solo aparece el de -10. Reproducción: `probe_state_findings_test.dart` → “dashboard forgets audits older than 45 days”.

### Impacto

- Deuda de auditoría invisible.
- Balances de turnos viejos sin cerrar.
- El administrador cree que está al día.
- A mayor antigüedad, más difícil encontrarlo manualmente.

### Recomendación

1. Consultar todas las pendientes, no solo 45 días, con paginación o un límite explícito visible (“mostrando las 50 más antiguas”).
2. Añadir un contador global y un acceso “ver todas” que no dependa del mes.
3. Si se mantiene el límite por rendimiento, mostrar “hay N pendientes anteriores” y un enlace.
4. Test: turno a -60 debe aparecer en el estado o en un contador.

### Test que falta

- Pendientes a -1, -30, -46, -365 días.
- Muchas pendientes (paginación).
- Cambio de año.

---

## R-13 · El status almacenado no coincide con la cobertura derivada (la semilla ya lo demuestra)

**Severidad:** P1 · Alto  
**Ubicación:** `lib/database/app_database.dart:166-176` (columna `status`), `shift_repository_impl.dart:441-481` (`_coverageStatus` solo se recalcula en algunos cambios), `schedule_planner.dart:102-121` (status al generar) y `database_seeder.dart` (status fijados a mano).

### Síntoma

`status` es un campo redundante que se guarda, pero la UI también calcula `isCoverageDeficit` a partir de asignaciones + plantilla. No hay una única fuente de verdad ni un trigger que mantenga el status. Resultado: un turno puede estar `DEFICIT_OPERATIVO` con 3/3 personas y 1/1 activo, o `PLANIFICADO` con 0/2.

La propia semilla `demoFull` lo demuestra:

```text
{shift_id: shift-p0-tpl-dawn, status: DEFICIT_OPERATIVO,
 target_quota: 3, min_active_profiles: 1, effective: 3, active: 1}
```

`edgeRest` tiene 6 turnos `PLANIFICADO` con 1/2 o 0/1, y `edgeGender` 2 con 0/2. El auditor de invariantes los detecta todos.

### Evidencia

`tools/probes/invariant_audit_test.dart`:

```text
SCENARIO demoFull: status_vs_derived_coverage: 1
SCENARIO edgeRest: status_vs_derived_coverage: 6
SCENARIO edgeGender: status_vs_derived_coverage: 2
```

### Impacto

- Badges, filtros y contadores pueden contradecirse.
- Un turno “deficitario” puede estar completo; uno “planificado” puede estar vacío.
- Reglas que dependen de `status` (por ejemplo, bloquear auditoría) usan un valor que puede estar obsoleto.
- Editar plantilla o desactivar un vecino no recalcula el status.

### Recomendación

1. Elegir una fuente de verdad:
   - **Derivar** siempre el estado de cobertura y no guardarlo, o
   - guardarlo y recalcularlo en **todos** los caminos (generación, add/remove/move/swap, sustitución, auditoría, edición de plantilla, baja de vecino) con un servicio único.
2. Si se guarda, añadir triggers SQLite o un `rebuildStatusForShift/All` y ejecutarlo tras cambios de plantilla/vecino.
3. Corregir la semilla para que `demoFull`/`edgeRest`/`edgeGender` respeten la definición.
4. Añadir el invariante 5 de `tools/sql/invariant_checks.sql` a la suite.

### Test que falta

- Editar cupo de plantilla y verificar status de turnos existentes.
- Desactivar un vecino con turno futuro.
- Sembrar cada escenario y exigir 0 filas en `status_vs_derived_coverage`.

---

## R-14 · La política de género es blanda en el editor y dura en el resto

**Severidad:** P1 · Alto  
**Ubicación:** `shift_repository_impl.dart:1187-1202` (`_checkGender` crea `RuleViolation.soft`) frente a `schedule_planner.dart:307-315` (excluye hombres de `FEMALE_ONLY`) y `shift_repository_impl.dart:199-206` (sustitución los bloquea con `ValidationFailure`).

### Síntoma

En el editor manual se puede añadir, mover o intercambiar a un hombre en un turno `FEMALE_ONLY` con `allowOverride` y un motivo. En el planner y en la sustitución la misma regla es dura. La UI muestra “Requiere una excepción” y permite aplicarlo.

### Impacto

- La política de “solo mujeres” deja de ser una garantía.
- El mismo dato se comporta distinto según el camino.
- Un administrador puede saltarse una regla que el sistema presenta como obligatoria en otro lugar.
- Difícil de auditar: el override queda en el log, pero el log no se muestra (R-15/R-41).

### Recomendación

1. Decidir si `FEMALE_ONLY` es una regla dura o una preferencia. Si es dura, `_checkGender` debe crear `RuleViolation.hard` y todos los caminos deben coincidir.
2. Si se permite una excepción administrativa, documentarla y exigir un permiso/rol explícito, no un simple motivo.
3. Unificar las validaciones en un único `AssignmentPolicy` usado por planner, sustitución y editor.
4. Tests de paridad: misma operación por los tres caminos debe dar la misma severidad.

### Test que falta

- Hombre en turno `FEMALE_ONLY`: planner, sustitución, add, move, swap.
- Mujer en `MALE_ONLY` (apoyo) en los tres caminos.

---

## R-15 · Retirar o mover en un turno pasado evita la penalización y el log no se puede consultar

**Severidad:** P1 · Alto  
**Ubicación:** `shift_repository_impl.dart:731-813` (evaluación de `remove`/`move`/`swap`), `929-1042` (`_applyAssignmentChange`, no toca ledger) y `1028-1041` (inserta en `schedule_change_log`). No existe ningún repositorio/UI que lea `schedule_change_log`.

### Síntoma

Si un vecino no apareció en un turno de ayer y el turno aún no está auditado, el administrador puede usar “Quitar” en el editor. La asignación se borra, el turno queda en déficit y **no se inserta ningún `-1`** en el ledger. La ausencia desaparece sin penalización. Lo mismo con mover/intercambiar.

El único rastro es `schedule_change_log`, pero no hay consulta ni pantalla para verlo: es write-only.

### Evidencia

```text
PAST-REMOVE applied=true ledger=0 status=ShiftStatus.deficitOperativo
```

Reproducción: `probe_more_findings_test.dart` → “removing someone from a past shift avoids the ledger penalty”.

### Impacto

- Se puede eludir el sistema de puntos.
- No hay distinción entre “corrección administrativa” y “falta real”.
- El historial de overrides no es auditable por el usuario.
- La confianza en el ledger se erosiona.

### Recomendación

1. Separar acciones:
   - **Corrección**: “esta persona no debía estar”; no penaliza, pero requiere motivo y queda en un log visible.
   - **Ausencia**: “no vino”; penaliza y debe pasar por auditoría.
2. Bloquear `remove`/`move`/`swap` en turnos pasados si no están auditados, o forzar la auditoría primero.
3. Exponer `schedule_change_log` en una pantalla de historial con filtros por turno/vecino/fecha/motivo.
4. Añadir un test que verifique que una retirada en pasado no puede evitar la penalización sin un flujo explícito de corrección.

### Test que falta

- Remove en turno pasado no auditado.
- Move/swap en turno pasado.
- Verificación del log y del ledger.
- UI de historial de cambios.

---

## R-16 · Se puede sustituir a un refuerzo y penalizarlo antes de que haga la guardia

**Severidad:** P1 · Alto  
**Ubicación:** `shift_repository_impl.dart:139-156` (solo comprueba que el original exista y no esté `FALTA`) y `home_page.dart:583-597` / `replacement_bottom_sheet.dart` (permite abrir reemplazo sobre cualquier asignación efectiva, incluido un refuerzo).

### Síntoma

Un refuerzo (`is_substitute = 1`) está asignado y pendiente. Se abre “Reemplazar” sobre él y se elige otro refuerzo. El primero se marca `FALTA`, se le inserta `-1` por `INASISTENCIA` y el segundo ocupa su lugar. El primer voluntario es penalizado antes de que la guardia ocurra y sin haber faltado.

### Evidencia

```text
SUB-OF-SUB secondRight=true n2Balance=-1
```

Reproducción: `probe_more_findings_test.dart` → “a substitute can be substituted and penalized”.

### Impacto

- Se castiga a un voluntario por un cambio administrativo.
- Se puede encadenar sustituciones y generar deuda artificial.
- El mensaje “el refuerzo suma su punto al auditarlo” deja de ser cierto para el primero.
- Confusión en el ledger: dos refuerzos para el mismo hueco.

### Recomendación

1. Bloquear la sustitución de un refuerzo; si hay que cambiarlo, primero “regularizar” la sustitución (deshacerla) y luego reasignar.
2. Si se permite, no penalizar al refuerzo saliente: registrar un cambio de refuerzo sin `INASISTENCIA`.
3. Mostrar en la UI que un chip es refuerzo y qué acciones están permitidas.
4. Test: sustituir un refuerzo no debe crear `-1` en el ledger.

### Test que falta

- Refuerzo → otro refuerzo.
- Refuerzo → vacante.
- Refuerzo con `balance_impacted` ya en 1 (auditado) → bloqueo.

---

## R-17 · El estado de candidatos es compartido y `replacementShiftId` siempre queda `null`

**Severidad:** P1 · Alto  
**Ubicación:** `shifts_cubit.dart:48-85` (`copyWith`) y `268-299` (`loadReplacementCandidates`). El campo `replacementShiftId` se pasa en `276` pero `copyWith` lo anula si `clearCandidates == true` (`77-79`).

### Síntoma

`loadReplacementCandidates` emite:

```dart
state.copyWith(
  candidatesLoading: true,
  clearCandidates: true,
  replacementShiftId: shiftId,
  ...
)
```

y `copyWith` calcula:

```dart
replacementShiftId: clearCandidates ? null : (replacementShiftId ?? this.replacementShiftId)
```

Como `clearCandidates` es `true`, el `shiftId` se descarta. `replacementShiftId` nunca se setea y no se usa en ninguna parte. Los candidatos viven en un único estado global del `ShiftsCubit`; si se abre una hoja para el turno A y rápidamente otra para el turno B, la primera puede mostrar los candidatos de la segunda.

### Evidencia

```text
REPLACEMENT-ID requested=shift-123 actual=null
```

Reproducción: `probe_audit_timing_test.dart` → “copyWith clears replacementShiftId when starting a load”.

### Impacto

- Candidatos cruzados entre turnos.
- Posibilidad de asignar un refuerzo al turno equivocado si la UI no valida.
- Estado imposible de razonar y campo muerto.
- La hoja no puede protegerse contra respuestas fuera de orden.

### Recomendación

1. Corregir `copyWith`: `replacementShiftId` debe setearse explícitamente y no depender de `clearCandidates`; o separar “limpiar candidatos” de “limpiar turno”.
2. Mejor: mover el estado de candidatos a un cubit por hoja (`ReplacementCubit`) con su `shiftId`, en lugar de compartirlo en el cubit global.
3. Validar en `performSubstitution` que `state.replacementShiftId == shiftId`.
4. Test de dos cargas concurrentes para turnos distintos.

### Test que falta

- Abrir hoja A, abrir hoja B, verificar que A no ve candidatos de B.
- Cerrar A mientras carga B.
- `copyWith` unitario.

---

## R-18 · Cerrar el editor mientras carga lanza “Cannot emit new states after calling close”

**Severidad:** P1 · Alto  
**Ubicación:** `shift_editor_cubit.dart:82-133` (`loadTargets`, `loadNeighbors`, `evaluate`) y `135-161` (`apply`). No hay comprobación `isClosed` antes de `emit`.

### Síntoma

`ShiftEditorCubit` se crea con `BlocProvider` dentro de la hoja (`shift_editor_sheet.dart:28-31`). Si el usuario cierra la hoja mientras `loadTargets`/`evaluate`/`apply` está en vuelo, el `BlocProvider` cierra el cubit. Cuando la operación asíncrona termina, `emit` lanza `Bad state: Cannot emit new states after calling close`. En la app no se await-ea la llamada, así que queda como error asíncrono no manejado.

### Evidencia

```text
EMIT-AFTER-CLOSE error=Bad state: Cannot emit new states after calling close
```

Reproducción: `probe_state_findings_test.dart` → “closing the editor while a load is in flight throws”.

### Impacto

- Errores en consola/crash reporting.
- Posible estado inconsistente si el error se traga.
- Fácil de reproducir con redes/DB lentas o cierre rápido.
- Aplica a cualquier cubit efímero del proyecto.

### Recomendación

1. En cada método async: `if (isClosed) return;` antes de cada `emit` posterior al `await`.
2. O usar un helper `safeEmit` que compruebe `isClosed`.
3. En la UI, no cerrar la hoja con operaciones en vuelo o cancelar la operación.
4. Test con un repositorio lento y cierre del cubit.

### Test que falta

- Cerrar durante `loadTargets`, `evaluate`, `apply`.
- Cerrar dos veces.
- Cerrar antes de que arranque el `Future`.

---

## R-19 · Una carga de rango vieja puede sobrescribir una nueva (mes/datos cruzados)

**Severidad:** P1 · Alto  
**Ubicación:** `shifts_cubit.dart:183-206` (`loadRange`) y `208-233` (`generateShiftsRange`). No hay token de petición ni comparación de `rangeStart/rangeEnd` al recibir la respuesta.

### Síntoma

Si se llama `loadRange(octubre)` y luego `loadRange(noviembre)`, y la respuesta de octubre llega después, el estado final tiene `rangeStart = noviembre` (porque se setea al inicio de la segunda) pero `rangeShifts = octubre`. La UI muestra el mes equivocado con la etiqueta del mes correcto. Lo mismo al cambiar de mes rápido en el calendario.

### Evidencia

```text
RANGE-RACE rangeStart=2026-11-01 00:00:00.000 ids=[oct]
```

Reproducción: `probe_state_findings_test.dart` → “an older, slower range load can overwrite a newer one”.

### Impacto

- Datos de un mes mostrados bajo otro.
- El usuario puede editar/auditar el turno equivocado.
- Los contadores y la selección de día no coinciden.
- Difícil de reproducir y de reportar.

### Recomendación

1. Añadir un `requestId` incremental en el cubit; al recibir, descartar si no es el último.
2. O comparar `start`/`end` con `state.rangeStart/rangeEnd` antes de emitir.
3. Cancelar la petición anterior si es posible.
4. Aplicar el mismo patrón a `loadDashboard` y `loadReplacementCandidates`.
5. Test con dos `Completer` que completan en orden inverso.

### Test que falta

- Dos `loadRange` en orden inverso.
- Cambio rápido de mes en calendario.
- `loadDashboard` vs `generate` concurrentes.

---

## R-20 · La auditoría marca a todos “presente” por defecto, incluidos los refuerzos que ganan +1

**Severidad:** P1 · Alto  
**Ubicación:** `audit_shift_page.dart:30-36`:

```dart
assignment.attendanceStatus == AttendanceStatus.pendiente
    ? AttendanceStatus.presente
    : assignment.attendanceStatus
```

### Síntoma

Al abrir la auditoría, todas las asignaciones pendientes aparecen como `PRESENTE`. Un refuerzo pendiente aparece con impacto `+1`. Si el administrador pulsa “Guardar auditoría” sin revisar (o sin darse cuenta de una ausencia), se registran presencias y se pagan puntos. No hay un paso de confirmación por persona ni un resumen de “cambios respecto al estado previo”.

### Impacto

- Se pueden acuñar puntos para refuerzos que no asistieron.
- Se pueden ocultar faltas por prisa.
- La auditoría deja de reflejar la realidad y es terminal (R-06/R-21).
- Combinado con R-05, un descuido cierra el turno para siempre.

### Recomendación

1. Inicializar en `PENDIENTE` y exigir una decisión explícita por persona (presente/falta) antes de habilitar “Guardar”.
2. Mostrar un resumen “N presentes, M faltas, K sin decidir” y bloquear si K > 0.
3. Para refuerzos, destacar el `+1` y pedir confirmación.
4. Añadir un paso de confirmación final con el resumen.
5. Test de UI: abrir auditoría y verificar que “Guardar” está deshabilitado hasta decidir todos.

### Test que falta

- Auditoría con todos pendientes.
- Auditoría con un refuerzo pendiente.
- Intento de guardar sin decisiones.
- Resumen de impacto antes de guardar.

---

## Resumen P1

| ID | Cambio mínimo | Test |
|---|---|---|
| R-11 | Comparar intervalos, no solo fechas. | Solapamiento 22–02 + 00–04. |
| R-12 | No limitar pendientes a 45 días o mostrar el resto. | Turno a -60. |
| R-13 | Una sola fuente de verdad para status. | Invariante 5 en cada semilla. |
| R-14 | Unificar severidad de género. | Paridad planner/sustitución/editor. |
| R-15 | Separar corrección de ausencia; exponer log. | Remove en pasado. |
| R-16 | No penalizar al refuerzo saliente. | Refuerzo→refuerzo. |
| R-17 | Estado de candidatos por hoja; setear `replacementShiftId`. | Dos hojas concurrentes. |
| R-18 | `safeEmit`/`isClosed`. | Cerrar durante carga. |
| R-19 | Token de petición en `loadRange`. | Respuestas invertidas. |
| R-20 | Default `PENDIENTE` y bloqueo de guardado. | Guardar sin decidir. |
