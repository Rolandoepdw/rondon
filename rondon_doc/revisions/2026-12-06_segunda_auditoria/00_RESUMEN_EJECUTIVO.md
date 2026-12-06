# Resumen ejecutivo · Segunda auditoría

## Qué se revisó

- Correcciones de la primera auditoría y las decisiones D-001 a D-033.
- Módulos nuevos: snapshot de plantilla, reapertura de auditoría, change log, excepciones de calendario, borrado de turnos, baja de vecinos, backup/export/import, Google Drive, notificaciones locales y `EN_CURSO` derivado.
- Migraciones v5→v8 y compatibilidad de backups.
- Estado de presentación y flujos de UI nuevos.
- Suite de pruebas y su capacidad real de detectar regresiones.

No se usó la documentación como fuente de verdad. Se leyó `08_DECISIONS.md` porque el usuario lo indicó; cada decisión se contrastó con el código.

## Veredicto

La primera auditoría movió el proyecto de “core frágil” a “core razonablemente sólido”. Los P0 originales están cerrados y hay tests de regresión para ellos. La segunda auditoría no encontró corrupción de balances ni bypass de reglas duras comparables a R-01/R-02/R-03.

Pero la capa de producto nueva introdujo un patrón de riesgo: **la frontera temporal se resolvió por fecha, no por instante de fin**. Eso hace que un turno de hoy ya terminado siga siendo “futuro” para el repositorio, y que una excepción de calendario pueda borrar turnos pasados o en curso. Es el hallazgo S-01.

El segundo problema serio es de lectura: **el historial de cambios no soporta el `shift_id` nulo que introdujo D-027**. Después de borrar un turno, la pantalla de historial devuelve un error de casteo. S-02.

## Conteos

| Severidad | Cantidad |
|---|---:|
| P0 · Crítico | 1 |
| P1 · Alto | 5 |
| P2 · Medio | 10 |
| P3 · Bajo | 6 |
| **Total** | **22** |

## Prioridad inmediata

1. **S-01** · Unificar la frontera temporal con `hasEnded(now)` en:
   - `executeSubstitution`
   - `_evaluateAssignmentChange`
   - `deleteShift`
   - `setNeighborActive`
   - preview/cleanup de excepciones
   - UI de “Ajustar” en Home/Calendario
2. **S-02** · Hacer `ScheduleChangeLogEntry.shiftId` nullable y añadir test de historial tras borrado.
3. **S-03** · Sustituir la carga de todo el histórico por una consulta de pendientes con índice, paginación y sin N+1.
4. **S-04** · Reinsertar los ajustes de notificación faltantes al restaurar un backup.
5. **S-05** · Programar 7 avisos matutinos, no solo el de hoy.
6. **S-06** · Reprogramar recordatorios y refrescar cubits tras baja de vecino, excepción, restore y seed.

## Lo que la primera auditoría pedía y ya está

| ID original | Estado |
|---|---|
| R-01 doble reserva oculta | Corregido, test dedicado. |
| R-02 balance pisado | Corregido, test de ledger. |
| R-03 sustitución bajo mínimo | Corregido, test. |
| R-04 `.dart_tool` y tests | Corregido; ruta de escritorio + harness temporal. |
| R-05 auditoría parcial | Corregido, test. |
| R-06 reversión de ledger | Corregido con asientos compensatorios, test. |
| R-07 auditar antes de terminar | Corregido para el instante de fin; queda la frontera de edición S-01. |
| R-08 historia reescrita | Corregido con snapshot, test. |
| R-09 under-quota | Corregido, test. |
| R-10 add a déficit | Corregido, test. |
| R-11 solapamiento nocturno | Corregido por D-020 (`minDays >= 1`). |
| R-12 pendientes >45 días | Corregido, pero con regresión de rendimiento S-03. |
| R-13 status/cobertura | Corregido; invariantes de semillas en 0. |
| R-14 género blando | Corregido, test. |
| R-15 pasado editable | Corregido para fechas pasadas; queda S-01 para hoy terminado. |
| R-16 sustituir refuerzo | Corregido, test. |
| R-17 candidatos compartidos | Corregido con token y `replacementShiftId`; estado sigue global pero protegido. |
| R-18 emit tras close | Corregido con `_safeEmit`. |
| R-19 carrera de rango | Corregido con tokens de petición. |
| R-20 auditoría por defecto | Corregido: default pendiente y bloqueo de guardado. |
| R-21 sin reapertura/borrado | Corregido; S-02 afecta al historial. |
| R-22 borrado de vecino | Corregido: baja guiada; S-01 afecta a turnos de hoy terminados. |
| R-23 notificaciones/EN_CURSO | Implementado; S-05/S-06 son huecos de la implementación. |
| R-24 N+1 | Parcial: índices añadidos, pero sigue N+1 y ahora se carga todo el histórico. |
| R-25 seed no atómico | Corregido: una transacción. |
| R-26 migraciones | v1 corregido y v6/v7/v8 añadidos; S-09 queda v2→v3. |
| R-27 trigger update | Corregido, test. |
| R-28 UTC/local | Corregido. |
| R-29 swap inactivo | Corregido. |
| R-30 cupo add/move | Documentado en D-018; no es bug. |
| R-31 errores silenciados | Corregido en candidatos. |
| R-32 ficha de vecino | Cuadrilla con `watch`; errores de ledger aún discretos. |
| R-33 ajustes ignoran fallos | Corregido. |
| R-34 calendario día seleccionado | Corregido. |
| R-35 pasado editable | Corregido por fecha; S-01 queda hoy terminado. |
| R-36 tests pass-through | Parcial: quedan algunos, pero la integración mejoró mucho. |
| R-37 migraciones/triggers/Windows | Parcial: v5, triggers y path; faltan v1-v4/v6/v7 y Windows real. |
| R-38 orden | Corregido en consultas; S-08 en snapshot. |
| R-39 display order | Corregido al crear; S-08 al leer historial. |
| R-40 log write-only | Corregido con pantalla; S-02 la rompe tras borrar. |
| R-41 producto | Implementado: excepciones, borrado, backup. |
| R-42 medianoche | Sigue abierto (S-bajo). |
| R-43 copys/filtro crédito | Filtro crédito añadido; copys menores. |
| R-44 WhatsApp E.164 | Sigue abierto. |
| R-45 robustez | Parcial. |

## Señal de calidad

- 79 tests base verdes.
- 16 sondas de esta auditoría reproducen los hallazgos.
- Invariantes de las seis semillas: 0 filas.
- El proyecto compila limpio.

Lo que falta no es “más código”, es **probar las fronteras de tiempo y los estados especiales que los tests actuales no tocan**: turno de hoy terminado, excepción sobre fecha pasada, historial tras borrado, backup antiguo y ventana de recordatorios.

## Recomendación

No bloquees el uso de la app por S-03/S-05; son deuda de producto/rendimiento. **Sí bloquearía un uso con datos reales hasta corregir S-01 y S-02**, porque pueden borrar asistencia o dejar el historial inutilizable.
