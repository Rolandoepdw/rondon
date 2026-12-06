# Hallazgos críticos (P0)

## S-01 · La frontera “pasado / hoy ya terminado” no se aplica de forma uniforme

**Severidad:** P0 · Crítico  
**Decisión relacionada:** D-012 (auditar después de `ends_at`), D-013 (turnos pasados se auditan, no se replanifican), D-028 (la baja retira turnos futuros), D-029 (la excepción solo borra turnos seguros).

### Síntoma

El repositorio decide “pasado” con `shift.date.isBefore(today)` en varios caminos y con `s.date >= today` en otros. Ninguno usa el instante de fin (`hasEnded(now)`), aunque el modelo ya lo tiene. Consecuencias:

1. **Excepciones de calendario pueden borrar turnos pasados o en curso.**  
   `ScheduleExceptionRepositoryImpl._preview` considera “seguro” cualquier turno no auditado, sin decisiones y sin ledger. Un turno de ayer que quedó pendiente de auditar cumple esas condiciones y se borra al crear una excepción para esa fecha. La UI permite elegir fechas desde 2000 y arranca en **hoy**; un guardado rápido puede borrar la guardia de esta noche si aún no tiene decisiones.

2. **Un turno de hoy ya terminado sigue siendo planificable.**  
   `executeSubstitution`, `_evaluateAssignmentChange` y `deleteShift` comparan solo la fecha. A las 10:00, un turno de hoy 00:00–04:00 ya terminó, pero se puede sustituir, quitar, mover o borrar. Eso permite “arreglar” la asistencia sin pasar por la auditoría y sin asiento en el ledger.

3. **Dar de baja a un vecino borra su turno de hoy ya terminado.**  
   `setNeighborActive` selecciona `s.date >= today`, así que incluye los turnos de hoy, incluso los que ya terminaron. Si la asignación sigue `PENDIENTE`, la elimina. La persona queda de baja y el turno de esa noche desaparece de la auditoría.

4. **La UI ofrece “Ajustar” sobre turnos ya terminados.**  
   Home usa `canAdjust = audited || !date.isBefore(today)` y Calendario usa `audited || !_isPast(date)`. Ambos consideran “hoy” ajustable todo el día, aunque `hasEnded` ya sea verdadero. El botón “Auditar” aparece a la vez; el operador puede elegir el camino equivocado.

### Evidencia

```text
PREVIEW past.canApply=true past.safe=1
CREATE past right=true value=1
REMAINING shifts=[future-shift]
```

Un turno de hace 10 días, pendiente y sin ledger, se borra con una excepción.

```text
DEACT count=1
DEACT right=true
DEACT remaining=[]
DEACT active=0
```

La baja de un vecino elimina su asignación de un turno de hoy 00:00–04:00 ya terminado.

```text
ENDED-REMOVE right=true applied=true codes=[]
ENDED-REMOVE remaining=[]

ENDED-SUB right=true left=
ENDED-SUB remaining=[n1, n2]

ENDED-DELETE right=true left=
ENDED-DELETE remaining=0
```

Con reloj fijo en 2026-11-15 10:00 y un turno 2026-11-15 00:00–04:00, se permite quitar, sustituir y borrar.

Reproducción:

- `tools/probes/probe_exception_past_test.dart`
- `tools/probes/probe_ended_today_test.dart`

### Impacto

- **Pérdida de asistencia histórica**: un turno terminado se puede borrar antes de auditarlo.
- **Bypass del ledger**: quitar o sustituir después del fin evita la penalización que correspondería en la auditoría.
- **Bypass de D-013**: la regla “los turnos pasados se auditan” se cumple por fecha, no por tiempo real.
- **Excepciones destructivas**: la acción pensada para “no planificar el futuro” puede limpiar el pasado.
- **Baja de vecino destructiva**: una baja administrativa elimina una guardia que ya ocurrió.

### Recomendación

1. **Una sola función de frontera**, por ejemplo:

   ```dart
   bool isPlanningLockedFor(ScheduledShiftEntity shift, DateTime now) =>
       shift.hasEnded(now);
   ```

   Usarla en `executeSubstitution`, `_evaluateAssignmentChange`, `deleteShift`, `setNeighborActive` y en el preview de excepciones.

2. **Excepciones solo para fechas futuras**:
   - Rechazar `date <= today` (o al menos `date <= today` con turnos ya empezados/terminados).
   - Si se quiere limpiar una fecha pasada, exigir un flujo de corrección explícito con motivo y sin borrar asistencia.
   - El date picker debe tener `firstDate = tomorrow` para “nueva excepción”.

3. **Baja de vecino**:
   - Retirar solo asignaciones con `shift.startsAt.isAfter(now)`.
   - Si hay un turno en curso o terminado sin auditar, bloquear con un mensaje: “Audita o corrige ese turno antes de dar de baja”.
   - No tocar turnos auditados ni con asistencia decidida.

4. **Borrado de turno**:
   - Solo permitir turnos futuros (`startsAt > now`) sin historial.
   - Un turno terminado debe auditarse o reabrirse; no borrarse.
   - Si se permite borrar un turno en curso, que sea una operación explícita y no la acción por defecto.

5. **UI**:
   - `canAdjust` debe ser `audited || shift.startsAt.isAfter(now)` (o `!hasEnded`).
   - `canAudit` debe ser `!audited && hasEnded`.
   - Para un turno terminado no auditado, mostrar solo “Auditar” y, si acaso, “Reabrir” cuando ya esté auditado.

### Tests que faltan

- Reloj fijo, turno de hoy 00:00–04:00, ahora 10:00:
  - `executeSubstitution` → `Left`.
  - `changeAssignment` add/remove/move/swap → no aplicado con `pastShiftLocked`.
  - `deleteShift` → `Left`.
  - `setNeighborActive(false)` → `Left` y asignación intacta.
  - `previewCleanup` de hoy → `canApply == false`.
  - `previewCleanup` de ayer → `canApply == false`.
- Excepción con fecha de hoy y turno en curso → bloqueada.
- Excepción con fecha futura segura → permitida.
- UI: Home/Calendario no muestran “Ajustar” para un turno terminado.

### Criterio de aceptación

- Ningún camino de planificación puede modificar un turno cuyo `endsAt` ya pasó.
- Una excepción no puede borrar turnos pasados ni en curso.
- Una baja no puede eliminar asignaciones de turnos terminados o en curso.
- Todos los caminos usan la misma función de frontera y hay tests con reloj inyectado.
