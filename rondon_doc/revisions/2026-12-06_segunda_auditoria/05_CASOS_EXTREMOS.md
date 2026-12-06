# Casos extremos · segunda auditoría

Leyenda: **OK** cubierto y correcto; **PARCIAL** hay test o lógica parcial; **NO** sin cubrir; **BUG** reproducido con sonda.

## 1. Frontera temporal

| # | Escenario | Esperado | Actual | Estado | Ref. |
|---|---|---|---|---|---|
| 1 | Turno de ayer sin auditar, quitar asignación | Bloqueado; auditar | Bloqueado por fecha | OK | D-013 |
| 2 | Turno de hoy 00:00–04:00, ahora 10:00, quitar | Bloqueado; auditar | Se aplica | **BUG** | S-01 |
| 3 | Turno de hoy 00:00–04:00, ahora 10:00, sustituir | Bloqueado | Se aplica; quedan original FALTA + refuerzo | **BUG** | S-01 |
| 4 | Turno de hoy 00:00–04:00, ahora 10:00, borrar | Bloqueado | Se borra | **BUG** | S-01 |
| 5 | Turno de hoy 00:00–04:00, ahora 10:00, baja de vecino | Bloqueado | Se quita la asignación | **BUG** | S-01 |
| 6 | Turno de hoy 20:00–00:00, ahora 10:00, editar | Permitido (aún no empezó) | Permitido por fecha | OK (por fecha) | — |
| 7 | Turno de hoy 20:00–00:00, ahora 21:00, editar | Bloqueado (en curso) | Permitido por fecha | **BUG** | S-01 |
| 8 | Turno de hoy 20:00–00:00, ahora 01:00 del día siguiente | Bloqueado (terminó) | Fecha ya es pasada; bloqueado | OK | — |
| 9 | Turno de madrugada y “hoy” | No tratarlo como futuro | `hasEnded` correcto en auditoría | OK | D-012 |
| 10 | UI Home: turno terminado | Solo Auditar | Muestra Ajustar y Auditar | **BUG** | S-01 |
| 11 | UI Calendario: turno terminado | Solo Auditar | Muestra Ajustar y Auditar | **BUG** | S-01 |
| 12 | Excepción para ayer | Bloqueada | Se crea y borra el turno | **BUG** | S-01 |
| 13 | Excepción para hoy con turno en curso | Bloqueada | Se crea y borra | **BUG** | S-01 |
| 14 | Excepción para mañana | Permitida | Permitida | OK | D-029 |
| 15 | Excepción para fecha sin turnos | Permitida | Permitida | OK | — |
| 16 | Auditar turno de hoy ya terminado | Permitido | Permitido | OK | D-012 |
| 17 | Auditar turno de hoy en curso | Bloqueado | Bloqueado por `hasEnded` | OK | D-012 |

## 2. Excepciones de calendario

| # | Escenario | Esperado | Actual | Estado | Ref. |
|---|---|---|---|---|---|
| 18 | Excepción global futura con turnos seguros | Borrar y guardar | OK | OK | D-029 |
| 19 | Excepción global con turno auditado | Bloqueada | Bloqueada | OK | D-029 |
| 20 | Excepción global con asistencia decidida | Bloqueada | Bloqueada | OK | D-029 |
| 21 | Excepción global con ledger | Bloqueada | Bloqueada | OK | D-029 |
| 22 | Excepción por plantilla | Solo esa plantilla | OK | OK | D-022 |
| 23 | Global + específica misma fecha | Rechazar/avisar | Permitida | NO | S-11 |
| 24 | Duplicado mismo alcance | Rechazado | Rechazado | OK | — |
| 25 | Dos inserts concurrentes | Uno solo | Posible duplicado (sin UNIQUE) | **BUG** (bajo) | S-11 |
| 26 | Cleanup de turno vacío | Borrar | Borra | OK | — |
| 27 | Cleanup de turno con FALTA y ledger | Bloqueado | Bloqueado | OK | — |
| 28 | Cleanup de turno con FALTA sin ledger | Bloqueado | Bloqueado por `decided_count` | OK | — |
| 29 | Excepción borra turno pasado | Bloqueado | Borra | **BUG** | S-01 |
| 30 | Excepción borra turno en curso | Bloqueado | Borra | **BUG** | S-01 |
| 31 | Borrar excepción | No replanifica sola | No replanifica | OK | — |
| 32 | Copy “se volverá a planificar” | Debe decir “al planificar” | Dice “se volverá” | NO | S-20 |
| 33 | Excepción no refresca calendario | Refrescar | No refresca | **BUG** | S-16 |
| 34 | Excepción no reprograma avisos | Reprogramar | No reprograma | **BUG** | S-06 |

## 3. Historial de cambios

| # | Escenario | Esperado | Actual | Estado | Ref. |
|---|---|---|---|---|---|
| 35 | Log ADD normal | Visible | Visible | OK | D-021 |
| 36 | Log tras borrar turno | Visible con snapshot | `getChangeLog` devuelve `Left` | **BUG** | S-02 |
| 37 | `shift_id` nulo en modelo | Aceptado | Castea a String y falla | **BUG** | S-02 |
| 38 | Filtro por turno tras borrado | Ver historial del turno | 0 filas | **BUG** | S-17 |
| 39 | Filtro por vecino | Visible | Visible | OK | — |
| 40 | Filtro por acción | Visible | Visible | OK | — |
| 41 | Filtro por fecha | Inclusive | OK | OK | — |
| 42 | Búsqueda por motivo/nombre/plantilla | Visible | OK | OK | — |
| 43 | 600 logs | Paginación/total | 500 sin aviso | NO | S-07 |
| 44 | Log REOPEN_AUDIT | Visible | Visible | OK | — |
| 45 | Log DELETE_SHIFT | Visible | Rompe la página | **BUG** | S-02 |
| 46 | Log de vecino borrado | Nombre snapshot | No hay snapshot de nombre | PARCIAL | — |
| 47 | Logs tras backup/restore | Visibles | Fallan si hay `shift_id` nulo | **BUG** | S-02 |
| 48 | Orden por fecha/hora | Descendente | OK | OK | — |
| 49 | Timestamps UTC | Hora local | `toLocal()` | OK | — |

## 4. Auditoría y reapertura

| # | Escenario | Esperado | Actual | Estado | Ref. |
|---|---|---|---|---|---|
| 50 | Auditoría completa | Cierra | Cierra | OK | — |
| 51 | Auditoría parcial | Rechaza | Rechaza | OK | R-05 |
| 52 | Auditar antes de `ends_at` | Rechaza | Rechaza | OK | D-012 |
| 53 | Falta → presente | Revierte | Revierte | OK | R-06 |
| 54 | Presente → falta | Penaliza/compensa | Compensa si `balance_impacted` | OK | R-06 |
| 55 | Reabrir auditoría | Revierte neto | Revierte | OK | D-005 |
| 56 | Reabrir dos veces | No duplica | Neto 0, no inserta | OK | — |
| 57 | Reabrir sin motivo | Rechaza | Rechaza | OK | — |
| 58 | Reabrir turno no auditado | Rechaza | Rechaza | OK | — |
| 59 | Refuerzo presente | +1 | +1 | OK | — |
| 60 | Refuerzo ausente | -1 | -1 | OK | — |
| 61 | Refuerzo sustituido | Bloqueado | Bloqueado | OK | D-006 |
| 62 | Turno sin asignaciones | Auditable | Auditable | OK | — |
| 63 | Notas de auditoría | Se guardan | Se guardan | OK | — |
| 64 | Auditar turno en curso | Bloqueado | Bloqueado | OK | — |
| 65 | Auditar turno futuro | Bloqueado | Bloqueado | OK | — |

## 5. Baja de vecino

| # | Escenario | Esperado | Actual | Estado | Ref. |
|---|---|---|---|---|---|
| 66 | Baja con turnos futuros pending | Retirar y loguear | OK | OK | D-028 |
| 67 | Baja con turno futuro decidido | Bloquear | Bloquea | OK | — |
| 68 | Baja con turno de hoy ya terminado | Auditar, no retirar | Retira | **BUG** | S-01 |
| 69 | Baja con turno en curso | Bloquear | Retira si pending | **BUG** | S-01 |
| 70 | Baja con turno auditado y PENDIENTE legacy | Bloquear | Retira | **BUG** | S-14 |
| 71 | Reactivar | Vuelve a reparto | OK | OK | — |
| 72 | Historial/ledger | Se conserva | Se conserva | OK | — |
| 73 | Recordatorio tras baja | Se actualiza | No se actualiza | **BUG** | S-06 |
| 74 | Home/Calendario tras baja | Se actualiza | No se actualiza | **BUG** | S-06 |

## 6. Backup, export, import y Drive

| # | Escenario | Esperado | Actual | Estado | Ref. |
|---|---|---|---|---|---|
| 75 | Backup v8 completo | Restaura todo | OK | OK | D-023 |
| 76 | Restaurar dos veces | Idempotente | OK | OK | — |
| 77 | Export a archivo | Copia | OK | OK | D-032 |
| 78 | Import desde archivo | Restaura | OK | OK | — |
| 79 | Backup v7 sin claves de notificación | Completar defaults | Claves ausentes; toggles no-op | **BUG** | S-04 |
| 80 | Backup con tabla faltante | Rechazar | Rechaza | OK | — |
| 81 | Backup más nuevo | Rechazar | Rechaza | OK | — |
| 82 | JSON corrupto | Rechazar sin cambios | Rollback | OK | — |
| 83 | Restore sin backup previo | Ofrecer/crear copia | Solo advierte | NO | S-12 |
| 84 | Drive upload | Sube | Implementado; no test real | PARCIAL | — |
| 85 | Drive download | Restaura | Implementado; no test real | PARCIAL | — |
| 86 | Drive sin OAuth | Aviso | Aviso | OK | — |
| 87 | Drive restore sin copia local | Crear copia | No crea | NO | S-12 |
| 88 | Backup tras restore | Claves nuevas | Depende del backup | **BUG** | S-04 |
| 89 | Restore refresca calendario | Refrescar | No `loadRange` | **BUG** | S-16 |
| 90 | Restore refresca recordatorios | Reprogramar | Sí (`_refreshAllCubits`) | OK | — |

## 7. Notificaciones

| # | Escenario | Esperado | Actual | Estado | Ref. |
|---|---|---|---|---|---|
| 91 | 7 días de avisos nocturnos | 7 | 7 | OK | — |
| 92 | 7 días de avisos matutinos | 7 | 1 | **BUG** | S-05 |
| 93 | App cerrada varios días | Avisos programados | No hay matutinos futuros | **BUG** | S-05 |
| 94 | Master off | Cancela | Cancela | OK | — |
| 95 | Master on | Pide permiso y programa | OK | OK | — |
| 96 | Cambio de hora | No duplica | IDs estables | OK | — |
| 97 | Baja de vecino | Actualiza nombres | No | **BUG** | S-06 |
| 98 | Excepción | Cancela turnos | No | **BUG** | S-06 |
| 99 | Linux | No scheduler documentado | Aviso | OK | D-030 |
| 100 | Test notification sin init | Aviso claro | Dice “enviada” | PARCIAL | — |
| 101 | Payload `audits` | Abrir auditorías | Va a Home | PARCIAL | — |

## 8. Rendimiento y arranque

| # | Escenario | Esperado | Actual | Estado | Ref. |
|---|---|---|---|---|---|
| 102 | 300 turnos, lectura amplia | Rápido | 188 ms | PARCIAL | S-03 |
| 103 | 3.000 turnos | < 1 s | ~1,9 s extrapolado | NO | S-03 |
| 104 | Dashboard con 5 años | Solo pendientes | Carga todo | NO | S-03 |
| 105 | Arranque | UI primero | Espera reschedule | NO | S-03 |
| 106 | Reemplazos con 100 vecinos | Batch | 2N consultas | NO | R-24 |
| 107 | Cuadrillas | Batch | N+1 | NO | R-24 |
| 108 | Historial 600 | Paginado | 500 | NO | S-07 |

## 9. Migraciones

| # | Escenario | Esperado | Actual | Estado | Ref. |
|---|---|---|---|---|---|
| 109 | v1→v8 | Migra | v2 drop app_settings + create | OK (no test real) | — |
| 110 | v2→v8 con duplicados | Consolidar | Borra asignaciones | **BUG** | S-09 |
| 111 | v3→v8 | Snapshots/excepciones | Implementado | OK | — |
| 112 | v4→v8 | Change log | Implementado | OK | — |
| 113 | v5→v8 | Snapshot/log/settings | Test v5 | PARCIAL | S-18 |
| 114 | v6→v8 | Change log v7/v8 | Implementado | PARCIAL | S-18 |
| 115 | v7→v8 | Notificaciones | Implementado | PARCIAL | S-18 |
| 116 | Fixture v5 realista | Tablas completas | Incompleto | NO | S-18 |

## 10. Estado, UI y tests

| # | Escenario | Esperado | Actual | Estado | Ref. |
|---|---|---|---|---|---|
| 117 | Cambio de mes | Día seleccionado coherente | OK | OK | R-34 |
| 118 | Cerrar editor en carga | Sin error | `_safeEmit` | OK | R-18 |
| 119 | Dos cargas de rango | Gana la última | Tokens | OK | R-19 |
| 120 | Dos hojas de reemplazo | Sin cruce | Token + `replacementShiftId` | PARCIAL | — |
| 121 | Doble clic planificar | Una | Dos | **BUG** | S-15 |
| 122 | App abierta a medianoche | “Hoy” actualizado | Sin timer | NO | R-42 |
| 123 | Test de ruta APPDATA | Temporal | Real | **BUG** | S-10 |
| 124 | Test de historial borrado | Debe fallar antes del fix | No existe | NO | S-02 |
| 125 | Test de excepción pasada | Debe fallar antes del fix | No existe | NO | S-01 |
| 126 | Test de turno hoy terminado | Debe fallar antes del fix | No existe | NO | S-01 |
| 127 | Test de backup v7 | Debe detectar claves | No existe | NO | S-04 |
| 128 | Test de 7 matutinos | Debe detectar 1 | No existe | NO | S-05 |
