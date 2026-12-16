# Plan de remediación

## Principios

- Primero lo que corrompe contabilidad o bloquea recuperación.
- Un cambio por unidad verificable; test que falle antes y pase después.
- Una sola fuente de verdad para triggers/índices y para normalización de excepciones.
- No romper decisiones de producto ya aceptadas (no ocultar auditorías antiguas, no perder decisiones).

## Orden recomendado

| Orden | Hallazgo | Esfuerzo | Riesgo si no se corrige |
|---:|---|---|---|
| 1 | T4-01 · triggers/índices en migración | Bajo | Balances incorrectos en toda base migrada |
| 2 | T4-02 · normalización de excepciones en restore | Bajo | Backups legacy irrestaurables o ambiguos |
| 3 | T4-03 · metadatos de sustitución/perfil | Bajo | Refuerzos pierden recompensa al re-auditar |
| 4 | T4-04 · ledger duplicado en consolidación | Medio | Doble impacto en balances migrados |
| 5 | T4-05 · token de paginación de pendientes | Bajo/Medio | Auditorías ocultas tras “Cargar más” |
| 6 | T4-06 · recuperación de migración abortada | Medio | App inutilizable ante conflicto legacy |

## 1. T4-01 · Garantizar triggers e índices en `_onUpgrade`

### Cambio propuesto

- Extraer helpers idempotentes:
  - `_ensureLedgerTriggers(db)` con `CREATE TRIGGER IF NOT EXISTS` para AI, AD y AU.
  - `_ensureIndexes(db)` con `CREATE INDEX IF NOT EXISTS` para todos los índices de `_createDB`.
- Llamarlos desde `_createDB` y al final de `_onUpgrade` (o en cada bloque relevante), de modo que cualquier base antigua termine con el mismo esquema que una nueva.
- Opcional: al final de la migración, detectar `neighbors.balance != SUM(ledger)` y corregir o registrar el desfase.

### Tests

- Test v2→v9: después de migrar, consultar `sqlite_master` y exigir los tres triggers y todos los índices de `_createDB`.
- Auditar `FALTA` tras migrar: ledger `-1`, balance `-1`.
- Reabrir auditoría: ledger neto `0`, balance `0`.
- Repetir abriendo dos veces la base (migración idempotente/no duplica triggers).

### Aceptación

`balance == SUM(ledger)` para cada vecino tras auditar y reabrir en una base migrada; `sqlite_master` coincide con una base nueva.

## 2. T4-02 · Normalizar excepciones en `restoreBackup`

### Cambio propuesto

- Antes de `txn.insert('schedule_exceptions', ...)`, normalizar la lista del payload:
  1. agrupar por fecha y alcance exacto `(date, COALESCE(shift_template_id, '*'))` y conservar una fila;
  2. si para una fecha existe una fila global, descartar las específicas.
- Extraer la regla a una función pura compartida con la migración para que no vuelvan a divergir.
- Considerar normalizar también `AUDITADO + PENDIENTE` si el restore acepta backups de versiones donde era posible.

### Tests

- Payload v8 con dos excepciones idénticas → `Right`, una fila.
- Payload v8 con global + específica → `Right`, solo global.
- Payload v8 con excepciones normales → se conservan todas.
- Restore de schema 10 sigue siendo `Left` sin tocar datos.

### Aceptación

Cualquier restore v8/v9 deja 0 filas en las consultas de duplicados exactos y de solapamiento global/específico.

## 3. T4-03 · Copiar metadatos al transferir decisión v2

### Cambio propuesto

En `_mergeDuplicateAssignments`, cuando `keeperPending && !duplicatePending`, actualizar además:

- `is_substitute`,
- `substitute_for_neighbor_id`,
- `effective_operational_profile`.

Documentar que la decisión del duplicado trae consigo su contexto de sustitución/perfil.

### Tests

- v2 con refuerzo `PRESENTE` y perfil `SUPPORT` → keeper conserva `is_substitute=1`, `substitute_for`, `SUPPORT`.
- Reabrir y re-auditar `PRESENTE` → ledger neto `+1` y balance actualizado.
- No-sustituto sigue sin generar recompensa.

### Aceptación

El refuerzo migrado mantiene su recompensa tras reabrir y re-auditar; la cobertura usa el perfil efectivo correcto.

## 4. T4-04 · Reconciliar ledger duplicado del mismo vecino

### Cambio propuesto

Antes de mover los ledger del duplicado:

- detectar si el mismo `neighbor_id` existe en keeper y duplicado;
- si ambos tienen decisión y ledgers que representan el mismo impacto, conservar un solo impacto o abortar con conflicto explícito;
- si las decisiones son distintas, ya aborta; mantenerlo.
- Si se descarta un ledger, ajustar `neighbors.balance` (preferiblemente dentro de la misma transacción; no confiar solo en triggers ausentes en bases viejas).

### Tests

- Dos duplicados `PRESENTE`/`PRESENTE` con ledger `+1` cada uno → una fila de ledger o `StateError` documentado, nunca net `+2`.
- Dos duplicados `FALTA`/`FALTA` → no net `-2`.
- Ledger de corrección legítimo (`+1` y `-1`) se conserva.

### Aceptación

Un turno consolidado tiene como máximo un impacto neto correspondiente a su única decisión de asistencia.

## 5. T4-05 · Token/estado propio para pendientes

### Cambio propuesto

- Añadir `_pendingRequest` en `ShiftsCubit` y descartar respuestas viejas, igual que `_dashboardRequest`.
- Evitar que `loadDashboard` pise la lista paginada de la hoja:
  - opción A: la hoja mantiene su propia lista local (no usa `state.pendingAuditShifts`);
  - opción B: `loadDashboard` actualiza solo el resumen (total + 7) y la hoja lee una página aparte.
- Para “Cargar más”, calcular offset con el número de filas cargadas por la hoja o usar cursor `(date, id)`.

### Tests

- Reproducir `probe_pending_race_test.dart` con un repositorio con compuerta: 120/120 sin huecos.
- Dos `loadPendingAudits` concurrentes: gana la última solicitud, no se mezclan páginas.
- Cerrar la hoja durante una carga no deja estado inconsistente.

### Aceptación

`missing == 0` y `pendingAuditShifts.length == total` tras cargar todas las páginas aunque ocurra un `loadDashboard` intermedio.

## 6. T4-06 · Recuperación de migración abortada

### Cambio propuesto

- Convertir el `StateError` en una excepción de dominio con mensaje claro.
- En arranque, si la migración falla por conflicto, mostrar pantalla/mensaje con opciones:
  - exportar/copiar archivo de base,
  - reintentar,
  - (si producto lo aprueba) elegir política de resolución.
- No reintentar en bucle sin avisar.

### Aceptación

El usuario entiende el conflicto y puede conservar sus datos sin herramienta externa.

## Verificación final

```powershell
flutter analyze --no-pub
flutter test --no-pub
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-16_cuarta_auditoria\tools\run_audit.ps1
```

Además:

- ejecutar las 7 sondas de `2026-12-12_tercera_auditoria/tools/probes` (deben seguir mostrando los fixes),
- ejecutar `tools/sql/invariant_checks.sql` sobre una copia de una base migrada real,
- convertir las 5 sondas nuevas en tests de regresión.
