# Resumen ejecutivo · Tercera auditoría

## Método

- Base: commit `35def4a`, árbol limpio.
- Fuentes: código actual, tests actuales, salidas de `flutter analyze`, `flutter test` y sondas propias.
- No se usó documentación funcional para interpretar reglas; solo se citan decisiones concretas cuando ya aparecían en la segunda auditoría.
- Sondas aisladas con `AppDatabase.databasePathOverride` y directorio temporal. No se tocó la base de la app.

## Resultado de la línea base

```text
flutter analyze --no-pub  -> No issues found! (19.5 s)
flutter test --no-pub     -> 91 tests, All tests passed!
sondas de la revisión     -> 7 tests, All tests passed!
```

Las sondas son diagnósticas: imprimen el estado observado y no fallan a propósito. Sus salidas están en `07_ANEXO_EVIDENCIAS.md`.

## Qué sigue bien

- La frontera “antes de empezar” se usa en las operaciones de planificación y la UI solo permite ajustar turnos futuros o auditados.
- El historial sobrevive al borrado mediante `shift_snapshot_id`.
- Las excepciones con limpieza solo se crean para fechas futuras y bloquean turnos auditados, con asistencia decidida o con ledger.
- La baja de vecino bloquea turnos iniciados, terminados, auditados con pendientes o con asistencia decidida.
- Restore crea copia de seguridad previa y reconstruye balances, ajustes y columnas v9.
- El guardia de generación concurrente y el refresco cruzado de cubits siguen presentes.

## Qué no está cerrado

### 1. Migración v2: auditoría incompleta (T-01)

La migración consolida asignaciones y ledger, pero si cualquiera de los turnos duplicados estaba `AUDITADO`, marca el turno conservado como `AUDITADO` sin reconciliar las asignaciones que siguen `PENDIENTE`. La sonda muestra:

```text
V2 audited_with_pending=[{id: keep, neighbor_id: n1, attendance_status: PENDIENTE}]
```

Si el mismo vecino estaba en ambos turnos, la asignación del duplicado se borra aunque estuviera `PRESENTE`; solo se mueve su ledger. El resultado es una auditoría histórica con una decisión perdida y un pendiente que ya no se puede cerrar por la vía normal (`auditShiftAttendance` devuelve `Right` si el turno ya está auditado).

### 2. Recordatorio nocturno por fecha (T-02)

El bloque nocturno busca turnos con `_isSameDay(shift.date, day)` y no mira `startsAt`, `endsAt` ni `status`. La sonda muestra el mismo aviso para tres casos distintos:

```text
EVENING ended_morning=[... 2026-12-12 20:00 ...]
EVENING audited_only=[... 2026-12-12 20:00 ...]
EVENING overnight=[... 2026-12-12 20:00 ...]
```

Un turno `00:00–04:00` recibe a las 20:00 el texto “Guardia de esta noche”; un turno auditado también. La segunda auditoría ya había señalado el caso en S-05, pero la respuesta solo corrigió la ventana matutina.

### 3. Lista de pendientes incompleta (T-03/T-04)

`home_page.dart` abre “Ver todas” con `loadPendingAudits(limit: 200)` y pinta la lista sin offset ni paginación. La sonda con 260 pendientes devuelve 200 y deja las 60 más antiguas solo accesibles con `offset: 200`, que la UI no usa:

```text
PENDING total=260 returned=200 first=2025-09-17 last=2025-03-02
PENDING nextOffset returned=60 first=2025-03-01 last=2025-01-01
```

Además, la consulta lee todas las filas no auditadas y filtra el fin en Dart antes de `skip/take`. Es deuda estructural, no un N+1.

### 4. Contratos y metadatos (T-05/T-06/T-07)

- `addException` no valida fecha futura; la sonda crea una excepción para `2026-12-02` con el turno todavía presente.
- La migración v9 deduplica solo el mismo alcance; un global y uno por plantilla de la misma fecha sobreviven y el índice único los permite.
- Los backups se etiquetan con `schemaVersion = 8` aunque la base es v9.

## Prioridad recomendada

1. **T-01**: no dejar nunca un `AUDITADO` con `PENDIENTE` tras migrar. Si hay pendientes, bajar el turno a estado planificable o abortar la consolidación con un aviso.
2. **T-02**: filtrar por instante y estado; no programar aviso nocturno si no queda una guardia planificada que empiece o transcurra por la noche.
3. **T-03**: paginar “Ver todas” con offset o cargar por demanda; no mostrar un total que la lista no puede alcanzar.
4. **T-05**: mover la validación de fecha futura a un único punto compartido por `addException` y `createExceptionWithCleanup`.
5. **T-06/T-07**: limpiar solapamientos legacy y alinear el metadato de backup con `db.getVersion()`.

## Conclusión

No hay un P0 nuevo. La app puede seguir usándose con los datos actuales, pero **no debería actualizarse una base v2 con duplicados ni confiar en el recordatorio nocturno** hasta corregir T-01 y T-02. T-03 afecta la promesa de “no ocultar auditorías antiguas” cuando el histórico supera 200 pendientes.
