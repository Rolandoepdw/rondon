# Resumen ejecutivo

## Qué se revisó

- Motor de planificación (`SchedulePlanner`, `GenerateCycleSchedule`).
- Sustituciones, auditoría y edición manual de turnos (`ShiftRepositoryImpl`).
- Ledger de puntos y triggers SQLite.
- Modelo de datos, migraciones y sembrado.
- Estado de presentación (`ShiftsCubit`, `ShiftEditorCubit`).
- Flujos de UI que disparan esas operaciones.
- Suite de pruebas y su infraestructura.

No se leyó la documentación funcional del proyecto. Las reglas se infirieron del código y de los tests.

## Veredicto

| Área | Estado |
|---|---|
| Separación de capas y estructura | Buena; consistente y fácil de seguir. |
| Motor de reparto | Buena base, pero con casos límite importantes. |
| Contabilidad de puntos | **Frágil**: el balance se materializa y hay caminos que lo pisan o no lo revierten. |
| Auditoría | **Peligrosa**: se puede cerrar antes de tiempo, parcial, y no se puede reabrir ni corregir. |
| Integridad de reglas duras | **Inconsistente**: la misma regla es dura en un camino y blanda en otro. |
| Persistencia de escritorio | **Riesgosa**: la base vive en `.dart_tool` y los tests borran la base real. |
| Pruebas | Hay buena intención de integración, pero faltan los casos que rompen: migraciones, concurrencia, edición concurrente, auditoría parcial, semillas coherentes. |

## Top 10

| ID | Severidad | Hallazgo | Impacto directo |
|---|---|---|---|
| R-01 | P0 | Un conflicto de mismo día puede quedar oculto detrás de una advertencia de descanso; con `allowOverride` se aplica y la persona queda en dos turnos el mismo día. | Doble reserva real. |
| R-02 | P0 | Editar un vecino escribe `balance` desde una entidad potencialmente obsoleta, pisando el valor que mantienen los triggers. | Pérdida/ganancia de puntos sin ledger. |
| R-03 | P0 | Una sustitución puede dejar el turno por debajo de `min_active_profiles` y aun así aplicarse con `allow_under_quota=0`. | Bypass de la regla de seguridad. |
| R-04 | P0 | En escritorio la BD vive en `<cwd>/.dart_tool/...`; los tests borran esa misma BD. Con la app abierta, la suite falla y puede tocar datos reales. | Pérdida de datos / tests no confiables. |
| R-05 | P0 | `auditShiftAttendance` acepta un mapa parcial y marca el turno `AUDITADO`; las asignaciones omitidas quedan `PENDIENTE` para siempre. | Turno bloqueado y balances sin actualizar. |
| R-06 | P0 | Cambiar una falta ya penalizada a presente no devuelve el punto; el ledger no se revierte. | Puntos incorrectos irreversibles. |
| R-07 | P0 | Se puede auditar un turno del mismo día antes de que empiece o termine; solo se compara la fecha. | Asistencia “registrada” antes de existir. |
| R-08 | P0 | Editar una plantilla cambia nombre, cupo, género y mínimo de turnos pasados ya auditados. | El historial se reescribe. |
| R-09 | P0 | `allow_under_quota` no cambia la decisión del editor manual: con `1` y con `0` la retirada exige override. | La configuración no hace lo que promete. |
| R-10 | P0 | Agregar una persona a un turno con déficit se trata como una excepción que requiere motivo. | Se penaliza administrativamente mejorar la cobertura. |

## Hallazgos por severidad

| Severidad | Cantidad |
|---|---:|
| P0 · Crítico | 10 |
| P1 · Alto | 10 |
| P2 · Medio | 15 |
| P3 · Bajo | 10 |
| **Total** | **45** |

## Lo que está bien y conviene preservar

- El planner es puro: no toca BD, no usa reloj y recibe todo por parámetro. Eso permite probarlo y razonarlo.
- La transacción de `changeAssignment` evalúa y aplica dentro de la misma transacción; es el camino correcto.
- `saveGeneratedShifts` guarda en una sola transacción.
- La auditoría es terminal por diseño y el test verifica que no se pague dos veces al refuerzo.
- Los triggers mantienen el balance en inserciones/borrados de ledger; el problema son los caminos que escriben `balance` directamente.
- El proyecto compila limpio (`flutter analyze` sin issues) y la suite base pasa en un entorno aislado.
- Hay tests de integración con SQLite real; es una buena base para subir el nivel de los casos.

## Recomendación de parada

Antes de usar la app con puntos reales:

1. Corregir R-01, R-02, R-03, R-05, R-06, R-07 y R-09.
2. Sacar la BD de `.dart_tool` y aislar los tests (R-04).
3. Añadir tests de regresión para cada uno de esos siete casos.
4. Recién después, abordar R-08, R-11 a R-20 y el resto.

El detalle y las reproducciones están en `01_HALLAZGOS_CRITICOS.md`, `02_HALLAZGOS_ALTOS.md` y `tools/`.
