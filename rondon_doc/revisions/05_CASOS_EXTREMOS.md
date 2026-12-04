# Casos extremos y no abarcados

Leyenda de estado:

- **OK**: el comportamiento es correcto y hay algún test que lo cubre.
- **PARCIAL**: hay test, pero no cubre la variante límite.
- **NO**: no hay test y/o el comportamiento es incorrecto.
- **BUG**: reproducido con una sonda.

## 1. Planificación

| # | Escenario | Esperado | Actual / riesgo | Estado | Ref. |
|---|---|---|---|---|---|
| 1 | Sin plantillas activas | Error claro, no generar | `ValidationFailure` | OK | `generate_cycle_schedule.dart:81-85` |
| 2 | Sin vecinos activos | No generar turnos vacíos o avisar | Genera turnos en déficit y dice “Planificación lista” | NO | R-13 |
| 3 | Sin cuadrillas | Reparto individual | `usableSquads` vacío; `_fillVacancies` cubre | OK | `schedule_planner.dart:36-42` |
| 4 | Una sola persona para 3 plantillas | No duplicar el mismo día | Bloquea por mismo día; deja déficits | OK | test “never assigns twice” |
| 5 | Rango de 1 día | Genera ese día | OK | OK | integración |
| 6 | Rango de 365 días | Rendimiento aceptable | N+1 y posible congelación | NO | R-24 |
| 7 | `endDate < startDate` | Error | `ValidationFailure` | OK | `generate_cycle_schedule.dart:38-42` |
| 8 | Rango que cruza año bisiesto | Fechas correctas | Aritmética de calendario | OK | — |
| 9 | Rango que cruza cambio de hora | No duplicar/saltar días | `DateTime(y,m,d+1)` | OK | comentario 87-92 |
| 10 | Turno ya existente en el rango | No duplicar | `existingShiftKeys` | OK | test “same range twice” |
| 11 | Turno existente con `FALTA` en el borde | La falta libera la fecha | Se excluye del `workDates` | OK | `generate_cycle_schedule.dart:109-112` |
| 12 | Turno existente fuera del rango pero cerca | Bloquea por descanso | Buffer `minDays+1` | OK | 87-92 |
| 13 | Plantilla inactiva con historial | No planificar, conservar historial | `getActiveTemplates` la excluye | OK | — |
| 14 | Cuadrilla vinculada a plantilla inactiva | No usarse o avisar | No se usa; sus miembros pueden caer como relleno en otras | PARCIAL | R-39 |
| 15 | Cuadrilla con un solo miembro y cupo 3 | Completar con otros | `_tryAssignSquad` asigna 1 y `_fillVacancies` completa | OK | `schedule_planner.dart:169-180,196-230` |
| 16 | Cuadrilla con miembros inactivos | Ignorarlos | Filtra por `neighborsById` | OK | — |
| 17 | Dos plantillas solapadas el mismo día | No asignar a la misma persona | Bloquea mismo día; puede generar déficit evitable | PARCIAL | R-11 |
| 18 | Turno nocturno 22–02 y 00–04 al día siguiente | No solapar | Con `minDays=0` los asigna a la misma persona | **BUG** | R-11 |
| 19 | `minDays = 0` | Permitir días consecutivos sin solapar | Permite solapamiento nocturno | **BUG** | R-11 |
| 20 | `minDays` negativo (BD corrupta) | Rechazar | `_passesRest` permite mismo día (`0 > -1`) | NO | R-45 |
| 21 | `minDays = 30` | Muchos déficits, sin error | Correcto | OK | — |
| 22 | `target_quota` enorme | No bloquear | Llena lo disponible; déficit | OK | — |
| 23 | `minActive > quota` (BD corrupta) | Rechazar o recortar | Planner recorta; status/cobertura usan valor crudo | NO | R-13 |
| 24 | Plantilla con `start == end` | Rechazar | La UI lo acepta; turno de duración 0 | NO | R-45 |
| 25 | Sembrar y planificar el mismo día | No duplicar | `existingShiftKeys` | OK | — |
| 26 | Generar dos veces con doble clic | Una sola operación | Dos generaciones concurrentes; una falla por unique | PARCIAL | R-19 |
| 27 | Regenerar para corregir déficits | Rellenar huecos existentes | No toca turnos existentes; solo crea faltantes | NO | R-13 |

## 2. Descanso, género y perfiles

| # | Escenario | Esperado | Actual / riesgo | Estado | Ref. |
|---|---|---|---|---|---|
| 28 | Mujer en turno `FEMALE_ONLY` | Permitida | OK | OK | planner |
| 29 | Hombre en `FEMALE_ONLY` | Bloqueado en todos los caminos | Planner/sustitución duro; editor blando | **BUG** | R-14 |
| 30 | Mujer en `MALE_ONLY` | Apoyo | `support` | OK | planner |
| 31 | Hombre en `MALE_ONLY` | Activo | OK | OK | — |
| 32 | Solo hay apoyos para un mínimo de activos | Déficit honesto | `_enforceSecurity` intenta reemplazar; si no, déficit | OK | `schedule_planner.dart:233-292` |
| 33 | Hay un activo libre y el cupo ya está lleno de apoyos | Reemplazar un apoyo por activo | `_enforceSecurity` lo hace | OK | — |
| 34 | Sustitución de activo por apoyo | Respetar mínimo | Puede quedar bajo mínimo | **BUG** | R-03 |
| 35 | Descanso de 3 días: turnos a 3 y a 4 días | 4 permitido, 3 no | `> minDays` | OK (semántica ambigua) | `_passesRest` |
| 36 | Turno en la misma fecha tras una falta | Permitido | `FALTA` se excluye | OK | — |
| 37 | Doble reserva oculta por descanso blando | Bloqueo duro | Override permite | **BUG** | R-01 |
| 38 | Turno de madrugada y “hoy” | Pertenencia correcta | Modelo solo fecha | **BUG** | R-07/R-11 |

## 3. Sustituciones

| # | Escenario | Esperado | Actual / riesgo | Estado | Ref. |
|---|---|---|---|---|---|
| 39 | Sustituto válido | Reemplaza y penaliza al original | OK | OK | integración |
| 40 | Sin candidatos | Lista vacía + opción vacante | OK | OK | `get_replacement_candidates.dart` |
| 41 | Sustituto inactivo | Bloqueado | `ValidationFailure` | OK | `shift_repository_impl.dart:195-197` |
| 42 | Sustituto ya asignado | Bloqueado | `ValidationFailure` | OK | 173-182 |
| 43 | Sustituto en descanso | Bloqueado | `RestPeriodViolationFailure` | OK | 216-233 |
| 44 | Sustituto el mismo vecino | Bloqueado | `ValidationFailure` | OK | 160-164 |
| 45 | Turno auditado | Bloqueado | `ValidationFailure` | OK | 133-137 |
| 46 | Turno futuro | Permitido (política actual) | Se aplica y penaliza antes | PARCIAL | R-06/R-07 |
| 47 | Turno pasado no auditado | Permitido (política actual) | Se aplica | PARCIAL | R-35 |
| 48 | Vacante con `allow_under_quota=0` | Bloqueado | `UnderQuotaNotAllowedFailure` | OK | 236-245 |
| 49 | Sustituto que deja bajo cupo | Bloqueado si `allow=0` | Se aplica | **BUG** | R-03 |
| 50 | Sustituto que deja bajo mínimo de activos | Bloqueado si `allow=0` | Se aplica | **BUG** | R-03 |
| 51 | Sustituir a un refuerzo | No penalizar o bloquear | Lo penaliza antes de la guardia | **BUG** | R-16 |
| 52 | Sustituto mujer en `MALE_ONLY` | Apoyo | OK | OK | 199-206, 235 |
| 53 | Sustituto hombre en `FEMALE_ONLY` | Bloqueado | OK | OK | 200-206 |
| 54 | El original ya está `FALTA` | Bloqueado | `ValidationFailure` | OK | 149-156 |
| 55 | El original ya tiene `balance_impacted` | No penalizar dos veces | No inserta ledger | OK | 249-274 |
| 56 | No hay plantilla del turno | Error | `ValidationFailure` | OK | 184-193 |
| 57 | Fallo de BD a mitad | Rollback | Transacción | OK | 248-311 |

## 4. Auditoría y ledger

| # | Escenario | Esperado | Actual / riesgo | Estado | Ref. |
|---|---|---|---|---|---|
| 58 | Todos presentes | Sin cambios de ledger (salvo refuerzos) | OK | OK | integración |
| 59 | Una falta | `-1` | OK | OK | — |
| 60 | Refuerzo presente | `+1` | OK | OK | integración |
| 61 | Refuerzo presente con deuda | `+1` con `RECUPERACION_DEUDA` | OK | OK | 377-392 |
| 62 | Refuerzo presente con crédito | `+1` con `COBERTURA_VOLUNTARIA` | OK | OK | — |
| 63 | Repetir auditoría | No duplicar | Devuelve `Right` sin cambios | OK | test |
| 64 | Auditoría parcial | Error | Marca auditado y deja pendientes | **BUG** | R-05 |
| 65 | Mapa vacío | Error | Marca auditado | **BUG** | R-05 |
| 66 | `PENDIENTE` explícito en el mapa | Error | Se salta y cierra | **BUG** | R-05 |
| 67 | Falta → presente | Revertir `-1` | No revierte | **BUG** | R-06 |
| 68 | Presente → falta | Insertar `-1` | Si `balance_impacted=1`, no inserta | **BUG** | R-06 |
| 69 | Auditar turno de hoy antes de terminar | Bloqueado | Permitido | **BUG** | R-07 |
| 70 | Auditar turno futuro | Bloqueado | Bloqueado | OK | 341-345 |
| 71 | Auditar turno pasado | Permitido | Permitido | OK | — |
| 72 | Turno sin asignaciones | ¿Permitido? | Marca auditado sin ledger | PARCIAL | R-05 |
| 73 | Notas de auditoría | Se guardan | Se guardan solo si `notes != null` | OK | 413-420 |
| 74 | Cambiar notas después | No permitido | No hay flujo | NO | R-21 |
| 75 | Reabrir auditoría | Debería existir | No existe | NO | R-21 |
| 76 | Editar vecino tras ledger | Balance intacto | Se pisa | **BUG** | R-02 |
| 77 | Mover ledger de vecino | Ambos balances ajustados | Ninguno se ajusta | **BUG** | R-27 |
| 78 | Borrar ledger | Balance se revierte | Trigger lo hace | OK | — |
| 79 | `delta = 0` | Rechazado | CHECK | OK | — |
| 80 | Timestamps en zona no UTC | Hora local correcta | Se muestra UTC como local | **BUG** (latente) | R-28 |
| 81 | Borrar vecino con ledger | Bloqueado | FK RESTRICT | OK (pero UX mala) | R-22 |

## 5. Edición manual

| # | Escenario | Esperado | Actual / riesgo | Estado | Ref. |
|---|---|---|---|---|---|
| 82 | Add a turno 1/3 | Aplicar sin excepción | Pide motivo | **BUG** | R-10 |
| 83 | Add a turno 3/3 | Excepción por sobrecupo | Blando, override | PARCIAL | R-30 |
| 84 | Add a turno 4/3 | Bloqueado o excepción | Blando, override | PARCIAL | R-30 |
| 85 | Move a turno lleno | Bloqueado | Duro | OK | test |
| 86 | Move a turno con hueco | Aplicar | OK | OK | test |
| 87 | Move en el mismo día | Permitido (cambia de turno) | `_checkNeighborAvailability` excluye ambos | OK | — |
| 88 | Swap de titulares | Sin ledger | OK | OK | test |
| 89 | Swap con refuerzo | Bloqueado | Duro | OK | test |
| 90 | Swap con inactivo | Bloqueado | No se valida | **BUG** | R-29 |
| 91 | Remove con `allow=1` | Permitido | Exige override | **BUG** | R-09 |
| 92 | Remove con `allow=0` | Bloqueado | Exige override (no duro) | **BUG** | R-09 |
| 93 | Remove de refuerzo | ¿Permitido? | Permitido; no revierte la sustitución | NO | R-16/R-21 |
| 94 | Remove en pasado | No evitar falta | Evita la penalización | **BUG** | R-15 |
| 95 | Add en pasado | ¿Corrección o falta? | Permitido sin auditoría | NO | R-35 |
| 96 | Editar turno auditado | Bloqueado | Bloqueado | OK | 619-629 |
| 97 | Editar turno inexistente | Error | `shiftNotFound` | OK | 607-618 |
| 98 | Vecino inexistente | Error | `neighborNotFound` | OK | 658-669 |
| 99 | Vecino inactivo (fuente) | Error | `neighborInactive` | OK | 670-680 |
| 100 | Asignación ya con asistencia | Bloqueada | `assignmentLocked` | OK | 705-715 |
| 101 | Turno destino auditado | Bloqueado | `shiftAudited` | OK | 645-655 |
| 102 | Override sin motivo | Bloqueado | `reasonRequired` | OK | 573-589 |
| 103 | Override con motivo | Aplica y loguea | OK | OK | test |
| 104 | Log de cambios visible | Debería | No hay UI | NO | R-40 |

## 6. Catálogos, vecinos y cuadrillas

| # | Escenario | Esperado | Actual / riesgo | Estado | Ref. |
|---|---|---|---|---|---|
| 105 | Crear vecino | OK | OK | OK | — |
| 106 | Editar vecino con historial | Balance intacto | Se pisa | **BUG** | R-02 |
| 107 | Desactivar vecino con turno futuro | Avisar/reemplazar | No avisa; sigue asignado | NO | R-13 |
| 108 | Borrar vecino sin historial | OK | OK | OK | — |
| 109 | Borrar vecino con historial | Explicar y ofrecer baja | Error crudo de FK | PARCIAL | R-22 |
| 110 | Reactivar vecino | OK | OK | OK | — |
| 111 | Mover vecino de cuadrilla | Consistente | `createSquad`/`updateSquad` actualizan | OK | — |
| 112 | Borrar cuadrilla | Miembros a rotación general | `base_squad_id = null` | OK | — |
| 113 | Crear plantilla | OK | OK | OK | — |
| 114 | Editar cupo de plantilla | Solo futuros | Reescribe pasados | **BUG** | R-08 |
| 115 | Editar género de plantilla | Solo futuros | Reescribe pasados | **BUG** | R-08 |
| 116 | Desactivar plantilla con turnos | Conservar turnos | Conserva | OK | — |
| 117 | Plantilla nueva con orden | Orden estable | `display_order = 0` | NO | R-39 |
| 118 | Dos plantillas mismo nombre | Desambiguar | Permitido | NO | R-43 |
| 119 | Nombre de vecino vacío vía API | Rechazar | DB permite `''` | NO | R-45 |
| 120 | Teléfono duplicado | Avisar | Permitido | NO | R-43 |

## 7. Estado, UI y concurrencia

| # | Escenario | Esperado | Actual / riesgo | Estado | Ref. |
|---|---|---|---|---|---|
| 121 | Cerrar editor durante carga | Sin error | `emit` tras close | **BUG** | R-18 |
| 122 | Cambiar de mes rápido | Datos del último mes | Respuesta vieja pisa | **BUG** | R-19 |
| 123 | Abrir dos hojas de reemplazo | Cada una con sus candidatos | Estado compartido | **BUG** | R-17 |
| 124 | Generar con doble clic | Una operación | Dos operaciones | PARCIAL | R-19 |
| 125 | Auditoría sin revisar | Bloquear guardado | Marca presente por defecto | **BUG** | R-20 |
| 126 | App abierta a medianoche | “Hoy” actualizado | Queda el día anterior | NO | R-42 |
| 127 | Cambiar de mes en calendario | Día seleccionado coherente | Conserva día viejo | NO | R-34 |
| 128 | Cargar escenario | Ajustes recargados | Valores locales viejos | NO | R-33 |
| 129 | Fallo al guardar ajuste | Error visible | Se ignora | NO | R-33 |
| 130 | Ficha de vecino con cuadrilla | Nombre correcto | Puede quedar “Ninguna” | NO | R-32 |
| 131 | Fallo de ledger | Error visible | Se ve “Sin movimientos” | NO | R-32 |
| 132 | Pantalla pequeña / teclado | Sin overflow | Hojas de 82–88% de altura | NO | — |
| 133 | Nombres largos | Sin overflow | Varios `Text` sin ellipsis | PARCIAL | — |
| 134 | Vecino sin teléfono | WhatsApp deshabilitado | OK | OK | home |
| 135 | WhatsApp número local | Normalizar | URL inválida | NO | R-44 |

## 8. Persistencia, migraciones y pruebas

| # | Escenario | Esperado | Actual / riesgo | Estado | Ref. |
|---|---|---|---|---|---|
| 136 | App abierta y tests | Tests aislados | Fallan 14/39 y usan BD real | **BUG** | R-04 |
| 137 | Instalación en `Program Files` | Datos escribibles | `.dart_tool` puede no serlo | **BUG** | R-04 |
| 138 | `flutter clean` | Datos intactos | Borra `.dart_tool` y la BD | **BUG** | R-04 |
| 139 | Upgrade v1→v2 | Migrar | Falla por `app_settings` | NO | R-26 |
| 140 | Upgrade v2→v3 con duplicados | Consolidar | Borra asignaciones | NO | R-26 |
| 141 | Downgrade de versión | Error claro | `onDowngrade` por defecto | NO | R-45 |
| 142 | Disco lleno | Error y rollback | Transacciones, pero seed no atómico | PARCIAL | R-25 |
| 143 | Semilla `demoFull` coherente | Status = cobertura | 1 turno incoherente | **BUG** | R-13 |
| 144 | Semilla `edgeRest` coherente | Status = cobertura | 6 incoherentes | **BUG** | R-13 |
| 145 | Semilla `edgeGender` coherente | Status = cobertura | 2 incoherentes | **BUG** | R-13 |
| 146 | Backup/export | Debería existir | No existe | NO | R-41 |

## Prioridad de cobertura

1. **R-01, R-02, R-03, R-05, R-06, R-07, R-09**: un test de regresión por cada uno.
2. **R-04**: infraestructura de BD aislada antes de seguir añadiendo tests.
3. **R-11, R-13, R-15, R-19, R-20**: casos de negocio/estado que hoy no tienen red.
4. **R-26, R-27, R-28**: datos históricos y migraciones.
5. **R-22, R-33, R-34, R-42**: UX que induce errores.
