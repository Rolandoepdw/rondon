# Tercera auditoría del core · 2026-12-12

> Revisión hecha **sin usar la documentación funcional como fuente de verdad**. Se contrastó el código, los tests y ejecuciones reales contra las decisiones citadas por la segunda auditoría. La base auditada es el commit `35def4a` (`docs: archive first audit and fix moved revision paths`), con el árbol limpio salvo esta carpeta.

## Contexto

La segunda auditoría cerró los P0/P1 de la primera y dejó una deuda explícita. Entre `3109d81` y `35def4a` no hubo cambios de producción: el segundo commit solo archivó la primera revisión y corrigió rutas de herramientas. Esta tercera revisión comprueba si las correcciones de la segunda siguen siendo ciertas, ejecuta la suite y las sondas, y busca estados que los tests actuales no tocan.

## Veredicto

El núcleo sigue sano en lo grande: `flutter analyze` está limpio y la suite base pasa con **91 tests**. Las correcciones S-01, S-02, S-06, S-11, S-12, S-13, S-14 y S-16 se ven reflejadas en el código y en los tests. No se encontró una regresión P0 nueva.

Sí quedan **dos huecos funcionales** que la segunda auditoría dio por cerrados o dejó a medias:

1. La consolidación de turnos duplicados de v2 puede terminar con un turno `AUDITADO` y asignaciones `PENDIENTE`, además de descartar una decisión de asistencia del duplicado. La suite actual solo cuenta filas y no detecta ese estado.
2. El recordatorio nocturno sigue eligiendo turnos **solo por fecha**. Un turno `00:00–04:00` recibe el aviso de las 20:00 después de haber terminado; un turno ya auditado también genera “Guardia de esta noche”.

Además, la lista “Ver todas” sigue mostrando como máximo 200 pendientes y no pagina: con 260 pendientes, las 60 más antiguas quedan ocultas. La consulta de pendientes también sigue recorriendo todas las filas no auditadas en Dart antes de aplicar `skip/take`.

## Hallazgos

| ID | Severidad | Hallazgo | Impacto |
|---|---|---|---|
| T-01 | P1 · Alto | La consolidación v2 deja un turno `AUDITADO` con asignaciones `PENDIENTE` y puede perder la decisión del duplicado para el mismo vecino. | Auditoría histórica incompleta; el turno ya no se puede volver a auditar sin reabrirlo. |
| T-02 | P2 · Medio | El recordatorio nocturno usa solo `shift.date`: ignora hora de fin y estado de auditoría. | Avisos tardíos o innecesarios; texto “esta noche” para una guardia que ya terminó. |
| T-03 | P2 · Medio | “Ver todas” carga `limit: 200` sin offset ni paginación; el total puede ser mayor. | Las auditorías pendientes más antiguas quedan fuera de la pantalla. |
| T-04 | P3 · Bajo | `getPendingAudits` filtra por instante de fin en Dart después de leer todas las filas no auditadas. | Coste lineal en cada arranque, cambio y reprogramación de recordatorios. |
| T-05 | P3 · Bajo | `addException` acepta fechas pasadas y crea la excepción sin limpiar el turno. | Contrato de repositorio inconsistente; puede dejar excepción + turno. La UI usa la ruta segura. |
| T-06 | P3 · Bajo | La migración v9 conserva excepciones solapadas (global + plantilla) que ya existían en v8. | Regla nueva solo aplicada en inserción; datos legacy siguen ambiguos. |
| T-07 | P3 · Bajo | `BackupService.schemaVersion` sigue en `8` aunque la base es v9. | Metadatos de backup incorrectos y comprobación de compatibilidad engañosa. |

## Verificado sin hallazgo

- El backup de seguridad previo a un restore **no** sobrescribe el archivo que se está restaurando: crea un archivo nuevo y el restore conserva el contenido original. Sonda `probe_backup_collision_test.dart`.
- La frontera temporal de planificación (`canBePlannedAt`) está aplicada en sustitución, borrado, movimiento e intercambio.
- Crear una excepción con limpieza para ayer/hoy se rechaza y no borra turnos.
- Baja de vecino y excepciones invocan `ShiftsCubit.refreshAfterChange()`.
- La restauración vuelve a calcular `display_order`, los snapshots del change log, los ajustes por defecto y los balances desde el ledger.

## Contenido

| Archivo | Contenido |
|---|---|
| `00_RESUMEN_EJECUTIVO.md` | Método, resultados y prioridades. |
| `01_HALLAZGOS_ALTOS.md` | T-01 en detalle. |
| `02_HALLAZGOS_MEDIOS.md` | T-02, T-03 y T-04. |
| `03_HALLAZGOS_BAJOS.md` | T-05, T-06 y T-07. |
| `04_CASOS_EXTREMOS.md` | Escenarios límite y lo que falta probar. |
| `05_COBERTURA_DE_PRUEBAS.md` | Qué cubre la suite y qué no. |
| `06_PLAN_DE_REMEDIACION.md` | Orden de corrección y criterios de aceptación. |
| `07_ANEXO_EVIDENCIAS.md` | Salidas exactas, referencias de código y sondas. |
| `08_VERIFICACION_EJECUTADA.md` | Comandos y resultados de la ejecución final. |
| `tools/` | Runner, sondas y SQL de invariantes. |

## Ejecución

```powershell
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-12_tercera_auditoria\tools\run_audit.ps1
```

El runner ejecuta `flutter analyze --no-pub`, la suite base y las sondas de esta carpeta. Las sondas usan `AppDatabase.databasePathOverride` y un directorio temporal; nunca abren la base real. El log queda en `tools/last_run.log`, ignorado por git.

## Seguridad

- `AuditHarness.reset()` crea `%TEMP%/rondon_audit2_*`.
- `cleanup()` cierra la base y borra el directorio temporal.
- No se modifica código de producción ni tests existentes en esta revisión.
