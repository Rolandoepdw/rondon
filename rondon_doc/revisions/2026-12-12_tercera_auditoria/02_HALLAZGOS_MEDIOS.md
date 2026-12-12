# Hallazgos medios

## T-02 · El recordatorio nocturno ignora hora de fin y estado de auditoría

**Severidad:** P2 · Medio<br>
**Área:** notificaciones (`ReminderScheduleBuilder`)<br>
**Estado:** confirmado con sonda; la segunda auditoría ya lo mencionaba dentro de S-05, pero la respuesta solo corrigió la ventana matutina.

### Ubicación

- `lib/features/notifications/domain/reminder_schedule.dart:79-115` · bloque nocturno.
- `lib/features/notifications/domain/reminder_schedule.dart:91-94` · selecciona por `_isSameDay(shift.date, day)`.
- `lib/features/notifications/domain/reminder_schedule.dart:129-130` · comparación solo de año/mes/día.
- `test/features/notifications/reminder_schedule_test.dart` · usa un solo turno nocturno por día; no cubre turnos de madrugada ni auditados.

### Síntoma

Para cada día de la ventana, si existe al menos un turno con esa fecha, se programa un aviso a la hora nocturna configurada. No importa:

- que el turno haya terminado antes (por ejemplo `00:00–04:00`),
- que el turno ya esté `AUDITADO`,
- que el turno no tenga nada que ver con la noche (podría ser un turno de mañana),
- que no quede ninguna guardia planificada que requiera aviso.

La sonda `probe_reminder_evening_test.dart` genera el mismo request para los tres escenarios:

```text
EVENING ended_morning=[
  202612122:2026-12-12 20:00:00.000:
  Hay guardia planificada, pero aún no tiene asignaciones.
]
EVENING audited_only=[
  202612122:2026-12-12 20:00:00.000:
  Hay guardia planificada, pero aún no tiene asignaciones.
]
EVENING overnight=[
  202612122:2026-12-12 20:00:00.000:
  Hay guardia planificada, pero aún no tiene asignaciones.
]
```

### Impacto

- El usuario recibe “Guardia de esta noche” cuando la guardia terminó por la mañana o ya está cerrada.
- El aviso puede sonar a trabajo pendiente cuando no hay nada que hacer; con el tiempo se ignora.
- Si el día solo tenía un turno auditado, se gasta una notificación y se ocupa un ID estable que no aporta información.
- El texto “Hoy rondan: …” puede incluir personas de un turno ya auditado o terminado.

### Recomendación

1. Construir el request nocturno a partir de turnos que sigan siendo relevantes a la hora del aviso:
   - no auditados,
   - cuyo `endsAt` sea posterior a la hora del aviso,
   - y, preferiblemente, cuyo `startsAt` sea anterior o cercano a la noche.
2. Si no queda ninguno, no programar el aviso de ese día.
3. Mantener el ID estable por fecha/tipo; si un día deja de tener guardia, `scheduleAll` debe cancelar el ID anterior.
4. Añadir tests con:
   - turno `00:00–04:00` y aviso a las 20:00 → sin aviso,
   - turno auditado `20:00–00:00` → sin aviso,
   - turno planificado `20:00–00:00` → con aviso,
   - día sin turnos → sin aviso,
   - día con turno terminado + turno nocturno → un solo aviso con los nombres del turno vigente.

### Criterio de aceptación

```text
ended_morning=[]
audited_only=[]
overnight=[1 request a las 20:00 con los nombres del turno]
```

Y la reprogramación tras auditar debe cancelar el aviso de esa noche.

---

## T-03 · “Ver todas” sigue limitada a 200 pendientes y oculta las más antiguas

**Severidad:** P2 · Medio<br>
**Área:** dashboard / lista de pendientes<br>
**Estado:** deuda reconocida en `09_RESPUESTA_AGENTE.md` de la segunda auditoría; ahora está cuantificada.

### Ubicación

- `lib/features/shifts/presentation/pages/home_page.dart:350` · `loadPendingAudits(limit: 200)`.
- `lib/features/shifts/presentation/pages/home_page.dart:382-385` · pinta `pending.length` sin offset.
- `lib/features/shifts/data/repositories/shift_repository_impl.dart:79-104` · la consulta ordena por fecha DESC y aplica `skip(offset).take(limit)`.
- `lib/features/shifts/presentation/cubit/shifts_cubit.dart:189-198` · el cubit acepta `offset` solo en el repositorio, no en la hoja.

### Síntoma

Con 260 pendientes, la hoja “Ver las 260 pendientes” muestra 200. Las 60 más antiguas no aparecen y no hay botón de página siguiente. La sonda `probe_pending_limit_test.dart` lo demuestra:

```text
PENDING total=260 returned=200 first=2025-09-17 last=2025-03-02
PENDING nextOffset returned=60 first=2025-03-01 last=2025-01-01
```

El repositorio sí permite `offset: 200`; la UI no lo usa. El orden es descendente, así que lo oculto es precisamente lo más antiguo, que es lo que R-12 quería proteger.

### Impacto

- El contador del dashboard dice 260, pero la pantalla no permite llegar a 60.
- Un turno antiguo puede quedar pendiente para siempre sin que el operador lo vea.
- El texto “Cierra cada noche para actualizar los balances” no se corresponde con una lista incompleta.
- La deuda crece con el tiempo: cuanto más viejo el histórico, más auditorías quedan fuera.

### Recomendación

- Implementar paginación real en la hoja: `offset` acumulado, botón “Cargar más” o scroll infinito, y texto “Mostrando X–Y de N”.
- Alternativa: cargar todas las pendientes bajo demanda si el volumen esperado es bajo, pero sin truncar silenciosamente.
- Mantener el orden actual (más recientes primero) y permitir llegar al final.
- Añadir test de widget con 201+ pendientes: el total, la primera página y la segunda deben ser coherentes.

### Criterio de aceptación

Con 260 pendientes, la UI debe permitir recorrer las 260 y mostrar un rango explícito; ninguna fila debe quedar inaccesible.

---

## T-04 · La consulta de pendientes sigue recorriendo todo el histórico no auditado

**Severidad:** P3 · Bajo (deuda de rendimiento)<br>
**Área:** `ShiftRepositoryImpl.getPendingAudits`<br>
**Estado:** S-03 se corrigió parcialmente (sin N+1), pero no se llevó el filtro temporal a SQL.

### Ubicación

- `lib/features/shifts/data/repositories/shift_repository_impl.dart:79-104` · `SELECT ... WHERE s.status != 'AUDITADO' AND s.date <= today ORDER BY s.date DESC`, luego `_hasEndedAt` en Dart y `skip/take`.
- `lib/features/notifications/data/reminder_coordinator.dart:54` · usa `getPendingAudits(limit: 0)` para el conteo; aun así recorre todas las filas.
- `lib/features/shifts/presentation/cubit/shifts_cubit.dart:145` · dashboard pide `limit: 7`; también recorre todo.

### Síntoma

El coste no está en hidratar (solo se hidrata la página), sino en leer y evaluar todas las filas no auditadas cada vez que se calcula el conteo o se abre el dashboard. Con años de datos y muchas auditorías cerradas, el `WHERE` deja pasar pocas filas; con muchas pendientes o turnos `DEFICIT_OPERATIVO`, el recorrido crece.

No se encontró un N+1: las asignaciones y plantillas se cargan por lote. La deuda es el escaneo lineal y la lógica temporal duplicada en Dart.

### Impacto

- Arranque y reprogramación de recordatorios con coste proporcional al histórico pendiente.
- La regla de “hoy ya terminó” vive en Dart (`_hasEndedAt`) y no en la consulta; es fácil que otra ruta la reimplemente mal.
- No es un fallo funcional actual; es deuda que se vuelve visible con varios años de uso.

### Recomendación

- Mover el filtro de fin a SQL cuando sea posible (comparar fecha + hora, con el caso de fin menor que inicio).
- O guardar un `ends_at` calculado al crear el turno y indexarlo.
- Mantener `limit: 0` como conteo dedicado sin hidratar.
- Añadir una prueba de rendimiento con 2,000–10,000 turnos y comparar antes/después.

### Criterio de aceptación

El conteo de pendientes no debe materializar todas las filas en Dart; la consulta debe devolver directamente el total y la página.
