# Hallazgos altos

## T-01 · La consolidación v2 deja auditorías incompletas y puede perder decisiones

**Severidad:** P1 · Alto<br>
**Área:** migración de datos (`AppDatabase._consolidateDuplicateShifts`)<br>
**Estado:** confirmado con sonda y con el fixture existente.

### Ubicación

- `lib/database/app_database.dart:215-275` · `_consolidateDuplicateShifts`.
- `lib/database/app_database.dart:266-273` · marca el turno conservado como `AUDITADO` si cualquier duplicado lo estaba.
- `lib/database/app_database.dart:237-253` · mueve asignaciones sin colisión y **borra** las que colisionan por `neighbor_id`.
- `lib/features/shifts/data/repositories/shift_repository_impl.dart:493-494` · una auditoría ya cerrada devuelve `Right` sin tocar asignaciones.
- `test/database/v2_migration_test.dart` · solo comprueba cantidad de turnos, estado, asignaciones movidas y ledger; no comprueba `AUDITADO + PENDIENTE`.

### Síntoma

La migración elige el primer turno por `rowid` como conservado. Si un duplicado posterior está `AUDITADO`, el conservado pasa a `AUDITADO` aunque sus propias asignaciones sigan `PENDIENTE`. El estado resultante viola el invariante que la propia app exige al auditar: una auditoría cerrada debe tener todas las asistencias decididas.

La sonda `probe_v2_migration_audit_test.dart` reproduce el caso con dos vecinos distintos:

```text
V2 shifts=[{id: keep, ... status: AUDITADO ...}]
V2 assignments=[
  {id: a1, scheduled_shift_id: keep, neighbor_id: n1,
   attendance_status: PENDIENTE, balance_impacted: 0},
  {id: a2, scheduled_shift_id: keep, neighbor_id: n2,
   attendance_status: PRESENTE, balance_impacted: 0}
]
V2 audited_with_pending=[{id: keep, date: 2026-11-20, neighbor_id: n1,
  attendance_status: PENDIENTE}]
```

Si el mismo vecino aparece en ambos turnos, la variante es peor: la asignación del duplicado se descarta y solo se mueve su ledger. La sonda `probe_v2_same_neighbor_test.dart` muestra una decisión `PRESENTE` borrada mientras el keeper queda `PENDIENTE` con un ledger `+1`:

```text
SAME assignments=[{id: a-keep, scheduled_shift_id: keep, neighbor_id: n1,
  attendance_status: PENDIENTE, balance_impacted: 0}]
SAME ledger=[{neighbor_id: n1, scheduled_shift_id: keep, delta: 1}]
SAME audited_with_pending=[{id: keep, neighbor_id: n1,
  attendance_status: PENDIENTE, balance_impacted: 0}]
```

### Impacto

- La asistencia histórica queda incompleta y no hay una bandeja que la reclame: el turno es `AUDITADO`, por lo que `getPendingAudits` lo excluye.
- `auditShiftAttendance` no la puede reparar: al ver `isAudited`, devuelve `Right` antes de mirar el mapa.
- El balance puede contener movimientos de un duplicado mientras la asignación conservada sigue pendiente; la UI muestra una auditoría cerrada que en realidad no lo está.
- Dar de baja al vecino queda bloqueado por la regla de “auditado con pendiente legacy” (S-14). La única salida es reabrir la auditoría, aceptar el motivo y volver a auditar; el operador tiene que descubrirlo.
- El test de v2 pasa en verde porque no consulta el invariante `AUDITADO + PENDIENTE`.

### Causa raíz

La consolidación trata el estado del turno como un booleano (`audited = any(...)`) y las asignaciones como filas independientes. No hay una reconciliación entre:

- el estado final del turno,
- la decisión de cada vecino,
- el ledger ya aplicado,
- y la regla de “no se cierra una auditoría con pendientes”.

### Recomendación

Elegir una política explícita y probarla:

1. **Conservar la auditoría solo si queda completa.** Tras mover asignaciones y ledger, comprobar que no haya `PENDIENTE`. Si hay alguna, no marcar `AUDITADO`; dejar el turno en `PLANIFICADO`/`REPLANIFICADO` para que aparezca en pendientes y pueda auditarse.
2. **Si se conserva `AUDITADO`**, decidir el pendiente con una regla de producto (por ejemplo, `FALTA` con su asiento) y documentarlo. No dejar `PENDIENTE`.
3. **Colisión por vecino:** si el keeper está pendiente y el duplicado tiene una decisión, mover la decisión (y el `balance_impacted`) al keeper antes de borrar la fila. Si ambos tienen decisiones incompatibles, abortar la migración con un mensaje claro en vez de elegir una silenciosamente.
4. **Ledger:** no mover un ledger `+1` a una asignación que queda `PENDIENTE` sin ajustar `balance_impacted` o la decisión.

### Tests que faltan

- v2 con dos vecinos: keeper pendiente + duplicado auditado/presente. Esperar 0 filas en `AUDITADO + PENDIENTE`.
- v2 con el mismo vecino en ambos turnos y decisión en el duplicado. Esperar que la decisión sobreviva o que la migración falle de forma explícita.
- v2 con ledger en el duplicado y keeper pendiente. Esperar coherencia entre `attendance_status`, `balance_impacted` y `balance_ledger_records`.
- Repetir el test para v3/v4/v5/v6/v7 si se añaden fixtures.

### Criterio de aceptación

Después de migrar cualquier base v2 con duplicados:

```sql
SELECT s.id, a.neighbor_id
FROM scheduled_shifts s
JOIN shift_assignments a ON a.scheduled_shift_id = s.id
WHERE s.status = 'AUDITADO' AND a.attendance_status = 'PENDIENTE';
-- 0 filas
```

y la decisión de asistencia del duplicado debe estar representada en el turno conservado o la migración debe haber fallado sin modificar datos.
