# Respuesta del agente · Segunda auditoría

## Veredicto

Se corrigieron **S-01 y S-02**, que eran los dos hallazgos que bloqueaban datos reales, y se cerró el resto de P1. También se corrigieron la mayoría de P2/P3. La deuda restante es menor y queda explícita al final.

## Estado por hallazgo

| ID | Estado | Cambio |
| :--- | :--- | :--- |
| S-01 | FIXED | Frontera única `startsAt.isAfter(now)` en sustitución, add/remove/move/swap, borrado y baja. Excepciones solo para fechas futuras. UI solo permite ajustar antes de empezar. |
| S-02 | FIXED | `shiftId` nullable + `shift_snapshot_id` estable. El historial se lee después de borrar y el filtro por turno funciona. |
| S-03 | FIXED | Carga por lotes de turnos/asignaciones/plantillas; `getPendingAudits(limit, offset)`; dashboard ya no carga todo el histórico; `reschedule` después de `runApp`. Sonda: 300 turnos de 188 ms a 25 ms. |
| S-04 | FIXED | `ensureSettingsDefaults` se ejecuta tras restaurar; `_setBool` inserta la clave si no existe. Test con backup sin claves v8. |
| S-05 | FIXED | 7 avisos matutinos en la ventana, no solo el de hoy. |
| S-06 | FIXED | `ShiftsCubit.refreshAll()` refresca dashboard, rango visible y recordatorios. Baja y excepciones lo invocan. |
| S-07 | FIXED | `getChangeLogPage(limit, offset)` con total; UI muestra “Mostrando X–Y de N” y navegación. |
| S-08 | FIXED | `display_order` viaja en el snapshot del turno (v9) y se usa al leer. |
| S-09 | FIXED | v2→v3 consolida asignaciones y ledger en el turno conservado, no los borra. Test con v2 real. |
| S-10 | FIXED | `resolveDefaultDatabasePath` acepta base temporal y el test ya no toca `APPDATA` real. |
| S-11 | FIXED | Índice único normalizado y rechazo de global + específica en la misma fecha. |
| S-12 | FIXED | `restoreBackup` crea una copia local previa antes de reemplazar datos. |
| S-13 | FIXED | `deleteShift` bloquea turnos con asistencia decidida, aunque no tengan ledger. |
| S-14 | FIXED | Baja bloquea turnos auditados con `PENDIENTE` legacy. |
| S-15 | FIXED | Guardia de generación concurrente en `ShiftsCubit`. |
| S-16 | FIXED | Restore/seed/clear refrescan también el rango del calendario. |
| S-17 | FIXED | Filtro por turno usa `shift_snapshot_id`. |
| S-18 | PARTIAL | Se añadió fixture v2 realista y test de duplicados; el fixture v5 sigue siendo mínimo. |
| S-19 | FIXED | Comentario de `dart_test.yaml` actualizado. |
| S-20 | FIXED | Copy de borrado de excepción corregido. |
| S-21 | FIXED | Normalización E.164: `+34`, `0034` y 9 dígitos locales; test. |
| S-22 | PARTIAL | Se quitó el nombre completo del log de alta; los `DatabaseFailure` crudos siguen pendientes de mapeo global. |

## Verificación

- `flutter analyze --no-pub`: limpio.
- `flutter test --no-pub`: **91 tests verdes**.
- Sondas de la auditoría: S-01, S-02 y S-04 ahora muestran el comportamiento corregido.
- Rendimiento de la sonda amplia: **25 ms** para 300 turnos.
- Migración v2→v9 y v5→v9 probadas.
- Build Windows release y arranque con `APPDATA` temporal pendientes de la verificación final de este commit.

## Deuda restante

- S-18: faltan fixtures v1, v3, v4, v6 y v7 completos. Hay v2 realista y v5 mínimo.
- S-22: mapear errores SQLite a mensajes de dominio y revisar otros logs con PII.
- S-03: la lista “Ver todas” carga hasta 200 pendientes; si algún día hay más, habrá que paginar esa hoja.
- La prueba de notificaciones en Windows sigue siendo de scheduler (pending ID), no de aparición visual del toast.
