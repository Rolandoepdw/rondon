# Hallazgos medios

## T4-03 · La consolidación v2 pierde metadatos de sustitución y perfil al transferir una decisión

**Severidad:** P2 · Medio<br>
**Área:** migración v2 (`AppDatabase._mergeDuplicateAssignments`)<br>
**Estado:** confirmado con sonda de migración + reapertura + re-auditoría.

### Ubicación

- `lib/database/app_database.dart:307-363` · `_mergeDuplicateAssignments`.
- `lib/database/app_database.dart:342-348` · cuando el keeper está `PENDIENTE` y el duplicado tiene decisión, solo copia `attendance_status` y `balance_impacted = 1`.
- `lib/features/shifts/data/repositories/shift_repository_impl.dart:564-590` · la recompensa al refuerzo (`+1` en auditoría de `PRESENTE`) depende de `is_substitute == 1`.

### Síntoma

La sonda `probe_v2_substitute_metadata_test.dart` parte de:

- keeper `keep` con `n1` `PENDIENTE`, no sustituto, perfil `ACTIVE`;
- duplicado `duplicate` auditado con `n1` `PRESENTE`, `is_substitute=1`, `substitute_for_neighbor_id='n2'`, perfil `SUPPORT`, ledger `+1`.

Tras migrar a v9, la asignación conservada es la del keeper con la decisión copiada, pero los metadatos del duplicado se perdieron:

```text
SUBMETA after-migration=[
  {id: a-keep, scheduled_shift_id: keep, neighbor_id: n1,
   is_substitute: 0, substitute_for_neighbor_id: null,
   attendance_status: PRESENTE, effective_operational_profile: ACTIVE,
   balance_impacted: 1}
]
```

Al reabrir la auditoría (`reopenShiftAudit`) y volver a auditarla como `PRESENTE`:

```text
SUBMETA reopenRight=true auditRight=true
net=0 expectedNet=1 rewardLost=true balance=1
```

`reopen` revierte el ledger (`+1` original y `-1` de reversión → net 0) y deja la asignación pendiente. Al re-auditar `PRESENTE`, como `is_substitute` ahora es `0`, no se inserta el `+1` de cobertura voluntaria. El refuerzo pierde el punto que sí habría conservado si la migración hubiera copiado el flag.

### Impacto

- El historial de sustituciones se pierde y el perfil efectivo puede cambiar el conteo de perfiles activos (`min_active_profiles`), la cobertura y las reglas de planificación.
- Reabrir y re-auditar un turno migrado deja al refuerzo sin recompensa; el ledger final queda en 0.
- Una decisión `FALTA`/`PRESENTE` no sustituta sí conserva el impacto, por lo que el fallo es específico de refuerzos o de perfiles no por defecto.
- El test `v2 consolidation preserves the decision of the same neighbor` no comprueba estos campos.

### Recomendación

Al transferir una decisión del duplicado al keeper, copiar además:

- `is_substitute`,
- `substitute_for_neighbor_id`,
- `effective_operational_profile`.

Si el keeper ya tenía otros metadatos (por ejemplo `is_substitute` distinto), decidir una política explícita y documentarla; la decisión del duplicado debería prevalecer junto con su flag.

### Tests que faltan

- v2 con mismo vecino, keeper pendiente y duplicado sustituto `PRESENTE`: verificar `is_substitute=1`, `substitute_for_neighbor_id` y perfil `SUPPORT`.
- Reabrir y re-auditar como `PRESENTE`: `SUM(delta)=1` y balance actualizado.
- Repetir con `FALTA` de sustituto.

---

## T4-04 · La consolidación v2 no reconcilia ledger duplicado del mismo vecino

**Severidad:** P2 · Medio<br>
**Área:** migración v2 (movimiento de `balance_ledger_records`)<br>
**Estado:** confirmado con sonda.

### Ubicación

- `lib/database/app_database.dart:233-247` · por cada duplicado llama a `_mergeDuplicateAssignments`, luego mueve todos los `balance_ledger_records` del duplicado al keeper y borra el turno.
- `lib/database/app_database.dart:307-363` · si ambos turnos tienen al mismo vecino con la misma decisión, borra la fila del duplicado sin mirar su ledger.

### Síntoma

La sonda `probe_v2_ledger_double_test.dart` crea dos turnos duplicados auditados con `n1` `PRESENTE` en ambos, cada uno con su ledger `+1` (`COBERTURA_VOLUNTARIA`) y balance legacy `2`. Tras migrar:

```text
DOUBLE assignments=1 ledgerRows=2 net=2 balance=2
DOUBLE ledger=[
  {neighbor_id: n1, scheduled_shift_id: keep, delta: 1, reason: COBERTURA_VOLUNTARIA},
  {neighbor_id: n1, scheduled_shift_id: keep, delta: 1, reason: COBERTURA_VOLUNTARIA}
]
```

Queda una sola asignación `PRESENTE` para un solo turno, pero dos asientos `+1` y un balance de `+2`. El mismo patrón ocurre con dos `FALTA` (`-2`).

### Impacto

- Un turno consolidado puede duplicar el impacto en el balance del vecino.
- La invariante `balance == SUM(ledger)` se mantiene, pero la regla de negocio “una asistencia por turno” no.
- El movimiento se copia antes de saber si la decisión del duplicado era la misma o si debía descartarse su impacto.
- No hay test que compare el neto esperado cuando ambos duplicados tienen ledger.

### Recomendación

Definir una política de reconciliación en la migración:

- Si dos asignaciones del mismo vecino tienen la misma decisión y ambas traen ledger con el mismo `reason`/`delta`, conservar un solo impacto o abortar como conflicto.
- Si ambas traen ledger pero las decisiones son iguales, no sumar ambos automáticamente; el turno duplicado no representa una segunda asistencia.
- Mantener los asientos de corrección legítimos (por ejemplo `+1` y `-1`) distinguibles por `reason`/`notes`.
- Añadir test con dos duplicados `PRESENTE`/`PRESENTE` y `FALTA`/`FALTA`.

### Criterio de aceptación

Para cada turno conservado y vecino, el neto del ledger debe corresponder a una sola decisión de asistencia (o la migración debe fallar de forma explícita si no puede determinarlo).

---

## T4-05 · Una carga del dashboard puede pisar “Cargar más” y saltar auditorías pendientes

**Severidad:** P2 · Medio<br>
**Área:** `ShiftsCubit.loadPendingAudits` / hoja de pendientes<br>
**Estado:** reproducido de forma determinista con repositorio con compuerta.

### Ubicación

- `lib/features/shifts/presentation/cubit/shifts_cubit.dart:189-224` · `loadPendingAudits` no usa token de petición; emite el resultado cuando termina.
- `lib/features/shifts/presentation/cubit/shifts_cubit.dart:138-185` · `loadDashboard` sí tiene `_dashboardRequest`, pero al terminar reemplaza `pendingAuditShifts` y `pendingAuditTotal` con la página de 7.
- `lib/features/shifts/presentation/pages/home_page.dart:381-390` · “Cargar más” calcula `offset = state.pendingAuditShifts.length`.

### Síntoma

Con 120 pendientes:

1. La hoja carga la página 1: `pendingAuditShifts` tiene 100 (ids `s-119`..`s-20`).
2. El usuario pulsa “Cargar más”: se lanza la consulta con `offset=100`.
3. Mientras la consulta está en vuelo, termina un `loadDashboard` en curso y reemplaza el slice por 7 filas (`s-119`..`s-113`).
4. La página 2 (`s-19`..`s-0`) se fusiona con el estado actual de 7 filas.

La sonda `probe_pending_race_test.dart` imprime:

```text
RACE initial=100 total=120
RACE after-dashboard=7 total=120
RACE final=27 total=120 missing=93 missingSample=[s-20, s-21, s-22, s-23, s-24]
```

Quedaron 27 filas visibles de 120: se perdieron 93 (`s-112`..`s-20`, 93 auditorías). La hoja no muestra error; el total sigue diciendo 120 y el botón permite seguir cargando, pero las filas saltadas no vuelven a aparecer hasta cerrar y reabrir la hoja (y ni siquiera así se recuperan si la consulta vuelve a competir).

### Impacto

- Auditorías pendientes desaparecen temporalmente de la hoja, justo el problema que T-03 quería cerrar.
- El offset se calcula a partir del largo del slice, que puede haber cambiado por otra carga; el resultado es un hueco no visible.
- Es una carrera realista: `refreshAfterChange()` se dispara tras auditar, dar de baja, crear excepciones o volver de una notificación; `HomePage` y la hoja comparten el mismo `ShiftsCubit`.

### Recomendación

1. Añadir `_pendingRequest` (contador) a `ShiftsCubit.loadPendingAudits`; descartar resultados de peticiones viejas.
2. Añadir un modo de carga de la hoja que no compita con el dashboard: por ejemplo `pendingSheetShifts` separado o un token que invalide el `loadDashboard` cuando la hoja está abierta.
3. Calcular el offset con el número de filas realmente cargadas por la hoja, no con el largo del slice compartido; o usar cursor `(date, id)` en lugar de offset.
4. Test de cubit con repositorio con compuerta que reproduzca `loadDashboard` durante `append:true` y exija conservar las 120 filas sin huecos.

### Criterio de aceptación

Con 120 pendientes y una recarga del dashboard en medio de “Cargar más”, la hoja debe terminar con las 120 filas alcanzables y sin duplicados; `missing == 0`.
