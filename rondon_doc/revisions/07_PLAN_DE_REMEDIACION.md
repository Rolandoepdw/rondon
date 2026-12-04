# Plan de remediación

El orden está pensado para **parar el daño** antes de embellecer. Cada fase tiene un criterio de salida verificable.

## Fase 0 · Contención (1–2 días)

Objetivo: que la app no pueda corromper datos ni saltarse reglas duras mientras se refactoriza.

### Tareas

1. **R-01 · disponibilidad**
   - Reescribir `_checkNeighborAvailability` para acumular todas las violaciones.
   - Consulta dedicada de mismo día (`EXISTS`) antes del descanso.
   - `return` eliminado; se prioriza dura sobre blanda.
   - Aceptación: test de blanda-antes-de-dura → `hasHardViolation` y `applied == false` con override.

2. **R-02 · balance**
   - `updateNeighbor` con mapa explícito sin `balance`.
   - `toMap` dividido en `toInsertMap` / `toUpdateMap` o eliminación de `balance` del mapa de update.
   - Aceptación: editar tras ledger mantiene `balance == SUM(delta)`.

3. **R-03 · sustitución**
   - Calcular cobertura resultante antes de aplicar.
   - Si `allow_under_quota == false`, bloquear si no cumple cupo y mínimo de activos.
   - Aceptación: activo→apoyo con mínimo 2 y `allow=0` → `Left`.

4. **R-05 · auditoría parcial**
   - Exigir que todas las asignaciones tengan estado distinto de `PENDIENTE`.
   - Aceptación: mapa incompleto → `Left`; turno no auditado.

5. **R-06 · reversión**
   - Diseñar asientos compensatorios o mover la penalización al cierre de auditoría.
   - Aceptación: falta→presente deja el balance correcto y registra el motivo.

6. **R-07 · ventana de auditoría**
   - Calcular `ends_at` desde fecha + horario (con cruce de medianoche).
   - Aceptación: no se puede auditar antes de `ends_at`; test con reloj inyectado.

7. **R-09 · under-quota**
   - `allow_under_quota = false` → déficit duro para operaciones que lo reduzcan.
   - `true` → permitido sin override.
   - Aceptación: matriz 0/1 × remove/move/swap/add.

8. **R-10 · add a déficit**
   - Solo advertir si el cambio empeora la cobertura.
   - Aceptación: add a 1/3 sin excepción.

9. **R-04 · persistencia**
   - Ruta de datos fuera de `.dart_tool` (`path_provider`/AppData).
   - `AppDatabase` con ruta inyectable.
   - Tests con directorio temporal; nunca la ruta de la app.
   - Aceptación: suite pasa con la app abierta; no se toca `rondon.db` de producción.

### Criterio de salida Fase 0

- Los 10 P0 tienen test de regresión.
- `flutter analyze` limpio.
- Suite verde en una copia temporal **y** con la app abierta (porque ya no comparten ruta).
- `tools/sql/invariant_checks.sql` no encuentra drift en una base recién sembrada (salvo el status, que se corrige en Fase 1).

---

## Fase 1 · Coherencia del modelo (3–5 días)

Objetivo: una sola fuente de verdad para estado, plantilla y ledger.

1. **R-13 · status**
   - Derivar el estado de cobertura o recalcularlo en un único servicio.
   - Corregir `demoFull`, `edgeRest`, `edgeGender`.
   - Aceptación: invariante `status_vs_derived_coverage` = 0 en todas las semillas.

2. **R-08 · snapshot de plantilla**
   - Guardar nombre, horario, cupo, mínimo y género en `scheduled_shifts` o versionar plantillas.
   - Historial lee la foto.
   - Aceptación: editar cupo/nombre/género no cambia turnos auditados.

3. **R-11 · intervalos horarios**
   - Comparar `starts_at`/`ends_at`, no solo fechas.
   - Aceptación: 22–02 + 00–04 bloqueado incluso con `minDays=0`.

4. **R-14 · política de género**
   - Unificar severidad en planner, sustitución y editor.
   - Aceptación: misma operación, misma severidad en los tres caminos.

5. **R-15/R-35 · pasado**
   - Separar corrección de ausencia; forzar auditoría para turnos pasados.
   - Exponer `schedule_change_log`.
   - Aceptación: remove en pasado no evita la penalización sin flujo explícito.

6. **R-21 · reapertura**
   - Flujo de reapertura con reversión contable y motivo.
   - Aceptación: auditar → reabrir → corregir → ledger consistente.

### Criterio de salida Fase 1

- Historial inmutable ante edición de catálogos.
- `status` coherente en semillas y tras cualquier cambio.
- No hay dos fuentes de verdad para cobertura.
- `balance == SUM(ledger)` siempre.

---

## Fase 2 · Confiabilidad de estado y UX (3–4 días)

1. **R-17 · candidatos por hoja** (cubit propio o `replacementShiftId` correcto y validado).
2. **R-18 · `safeEmit`/`isClosed`** en todos los cubits efímeros.
3. **R-19 · token de petición** en `loadRange`, `loadDashboard`, candidatos.
4. **R-20 · auditoría explícita** (default pendiente, bloqueo de guardado, resumen).
5. **R-32/R-33/R-34/R-42**:
   - Ficha de vecino con `watch` y errores visibles.
   - Ajustes comprueban `Either` y recargan tras seed.
   - Calendario actualiza día seleccionado al cambiar mes.
   - Recarga a medianoche / al recuperar foco.
6. **R-22 · baja de vecino** en lugar de borrado destructivo.

### Criterio de salida Fase 2

- No hay `emit` tras close en tests de concurrencia.
- La UI nunca muestra datos de un mes/turno distinto al solicitado.
- La auditoría no se puede cerrar sin decisión explícita.
- Los errores de escritura son visibles y no dejan la UI mintiendo.

---

## Fase 3 · Rendimiento y producto (1–2 semanas)

1. **R-24 · batch e índices**
   - `getShiftsByDateRange` con join + mapas.
   - `getReplacementCandidates` con una consulta de disponibilidad.
   - `getAllSquads` con un join.
   - Índices en `balance_ledger_records(neighbor_id)` y `(scheduled_shift_id)`.
   - Test de 365 días con umbral.

2. **R-23 · notificaciones/EN_CURSO**
   - Implementar scheduling con permisos y zona horaria, o retirar la sección.
   - Implementar transición `EN_CURSO` o eliminar el estado.

3. **R-25/R-26 · seed y migraciones**
   - Seed atómico.
   - Tests de migración v1/v2/v3.

4. **R-41 · producto**
   - Festivos/excepciones.
   - Borrar turno con auditoría.
   - Export/import y backup.
   - Historial de cambios visible.

5. **R-38/R-39/R-43/R-44/R-45 · pulido**
   - Orden estable.
   - `display_order` al crear.
   - Copys y WhatsApp E.164.
   - Mensajes de error de dominio.

### Criterio de salida Fase 3

- Generar 365 días no bloquea la UI (o se hace en background).
- Se puede exportar/restaurar.
- Se puede saltar una noche y corregir un turno.
- La app no depende de `.dart_tool` ni de que la app esté cerrada para testear.

---

## Cambios de arquitectura recomendados (transversales)

### 1. `AppDatabase` inyectable

```dart
class AppDatabase {
  AppDatabase({required this.path});
  final String path;
}
```

Registrar una instancia de producción y una de test. Esto resuelve R-04 y hace testeable todo lo demás.

### 2. Servicio único de cobertura

```dart
class CoverageService {
  CoverageResult compute(ShiftSnapshot shift, List<AssignmentSnapshot> assignments);
  ShiftStatus statusFor(CoverageResult result);
}
```

Usado por planner, repositorio, UI y auditor. Resuelve R-13/R-03/R-09/R-10.

### 3. Política de asignación única

```dart
class AssignmentPolicy {
  List<RuleViolation> evaluate(AssignmentChangeContext context);
}
```

Con severidades decididas en un solo lugar. Resuelve R-01/R-14/R-30.

### 4. Ledger append-only con compensaciones

- No actualizar ni borrar registros; insertar asientos con `reason` y `reverses_id`.
- `balance` derivado o mantenido por trigger solo desde inserciones.
- Resuelve R-02/R-06/R-27.

### 5. Snapshot de plantilla

- `scheduled_shifts` con `template_name`, `start_time`, `end_time`, `target_quota`, `min_active_profiles`, `allowed_gender`.
- Resuelve R-08.

### 6. Reloj inyectable

- `DateTime Function() now` en use cases y páginas.
- Permite tests deterministas de R-07/R-42.

---

## Orden sugerido de PRs

| PR | Contenido | Riesgo |
|---|---|---|
| 1 | `AppDatabase` inyectable + tests temporales | Bajo, pero toca todos los tests. |
| 2 | `updateNeighbor` sin balance + invariante | Bajo. |
| 3 | `_checkNeighborAvailability` acumulativo | Bajo. |
| 4 | Auditoría completa/parcial + ventana | Medio. |
| 5 | Cobertura única + `allow_under_quota` + add a déficit | Medio. |
| 6 | Sustitución con cobertura | Medio. |
| 7 | Ledger compensatorio + reapertura | Alto. |
| 8 | Snapshot de plantilla + migración | Alto. |
| 9 | Intervalos horarios | Medio. |
| 10 | Estado/UI/concurrencia | Bajo. |
| 11 | Rendimiento | Bajo. |
| 12 | Producto (festivos/backup/log UI) | Medio. |

## Métricas de éxito

- 0 hallazgos P0 abiertos.
- 0 filas en `balance_vs_ledger`, `audited_with_pending`, `same_day_double_booking`, `over_quota`, `status_vs_derived_coverage` en las semillas.
- Suite verde con la app abierta.
- 365 días generados por debajo del umbral acordado (p. ej., 3 s en escritorio).
- Historial de un turno auditado idéntico antes y después de editar cualquier plantilla/vecino.
- Auditoría imposible de cerrar con decisiones pendientes.
