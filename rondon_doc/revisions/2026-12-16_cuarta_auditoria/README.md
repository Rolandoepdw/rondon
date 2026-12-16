# Cuarta auditoría del core · 2026-12-16

> Revisión hecha **sin usar la documentación funcional como fuente de verdad**. Se contrastó el código, los tests, la migración real y ejecuciones con base temporal. La base auditada es el commit `e9e53a6` (`fix: close third-audit data and reminder defects`), con el árbol limpio salvo esta carpeta.

## Contexto

La tercera auditoría encontró siete hallazgos (`T-01`..`T-07`). El commit `e9e53a6` afirma cerrarlos todos y añade tests de regresión. Esta cuarta revisión comprueba esas correcciones, ejecuta la suite completa, vuelve a correr las sondas de la tercera auditoría y busca estados que los tests nuevos todavía no cubren.

## Veredicto

La suite pasa con **103 tests** y `flutter analyze` está limpio. Las siete sondas de la tercera auditoría muestran el comportamiento corregido: ya no queda `AUDITADO + PENDIENTE` en los casos probados, el recordatorio nocturno filtra turnos terminados/auditados, los pendientes paginan, `addException` rechaza fechas pasadas, v9 limpia solapamientos y el backup usa el schema real.

**Pero la revisión encontró seis hallazgos nuevos, uno de ellos crítico en bases migradas:**

1. La migración `oldVersion < 5` solo crea el trigger `trg_ledger_au`; **no crea `trg_ledger_ai` ni `trg_ledger_ad`**. Una base v2/v3/v4 migrada a v9 inserta movimientos de ledger sin actualizar `neighbors.balance`. La sonda muestra ledger `-1` y balance `0`; una base v9 nueva muestra `-1` y `-1`. También faltan índices que sí tiene una base nueva.
2. Restaurar un backup v8 **no normaliza excepciones**: si trae dos excepciones iguales, el restore falla por `UNIQUE constraint failed`; si trae una global y una por plantilla, ambas quedan restauradas. La limpieza v9 solo corre en `onUpgrade`, no en `restoreBackup`.
3. La consolidación v2 transfiere la decisión del duplicado al keeper, pero **no copia `is_substitute`, `substitute_for_neighbor_id` ni `effective_operational_profile`**. Si se reabre y vuelve a auditar, el refuerzo pierde su recompensa (`net=0` en vez de `1`).
4. La consolidación v2 mueve todos los ledger del duplicado sin reconciliar el impacto: si el mismo vecino estaba `PRESENTE` en ambos duplicados, queda **una asignación y dos ledger `+1`** (`net=2`).
5. `ShiftsCubit.loadPendingAudits` no tiene token de petición. Si un `loadDashboard` en curso termina durante “Cargar más”, el slice de pendientes se reduce a 7 y la página siguiente se fusiona con offset incorrecto: con 120 pendientes quedan **27 visibles y 93 saltados**.
6. Las decisiones v2 incompatibles abortan con `StateError` y dejan la base en v2; la app no ofrece una ruta para exportar o reparar esos datos (T4-06, menor porque el rollback evita pérdida).

## Hallazgos

| ID | Severidad | Hallazgo | Impacto |
|---|---|---|---|
| T4-01 | P0 · Crítico | La migración de bases v2/v3/v4 omite los triggers de INSERT/DELETE del ledger y varios índices. | Tras migrar, auditar o sustituir no actualiza el balance del vecino; contabilidad silenciosamente desincronizada. |
| T4-02 | P1 · Alto | `restoreBackup` no aplica la normalización de excepciones de v9. | Un backup v8 con excepciones duplicadas no se puede restaurar; uno con global + plantilla deja datos ambiguos. |
| T4-03 | P2 · Medio | La consolidación v2 no copia metadatos de sustitución/perfil al transferir una decisión. | Se pierde historial de refuerzo y, al reabrir y re-auditar, el refuerzo no cobra su punto. |
| T4-04 | P2 · Medio | La consolidación v2 no reconcilia ledger duplicado del mismo vecino. | Un único turno consolidado puede sumar doble impacto (`+2`/`-2`). |
| T4-05 | P2 · Medio | `loadPendingAudits` no tiene token; `loadDashboard` puede pisar la página en curso. | “Cargar más” puede saltarse decenas/cientos de auditorías pendientes. |
| T4-06 | P3 · Bajo | La consolidación v2 aborta con `StateError` crudo y sin ruta de recuperación en la app. | Una base con decisiones incompatibles queda en v2 y la app reintenta fallar en cada carga. |

## Verificado sin hallazgo

- Tercera auditoría T-01..T-07 corregida en los casos cubiertos por sus 7 sondas.
- `addException`, `previewCleanup` y `createExceptionWithCleanup` comparten la validación de fecha futura.
- La hoja “Ver todas” pagina 100 + 100 + 60 y llega a la más antigua en el test de widget.
- El filtro SQL de pendientes acierta mismo día, madrugada, en curso, auditado y fecha futura.
- Los backups en el mismo instante no se pisan (`_claimBackupFile` exclusivo).
- Un backup con `schemaVersion` 10 se rechaza antes de tocar datos.
- El backup de seguridad de un restore no sobrescribe el archivo restaurado.

## Contenido

| Archivo | Contenido |
|---|---|
| `00_RESUMEN_EJECUTIVO.md` | Método, resultados y prioridades. |
| `01_HALLAZGO_CRITICO.md` | T4-01 en detalle. |
| `02_HALLAZGOS_ALTOS.md` | T4-02. |
| `03_HALLAZGOS_MEDIOS.md` | T4-03, T4-04 y T4-05. |
| `04_HALLAZGOS_BAJOS.md` | T4-06 y observaciones menores. |
| `05_CASOS_EXTREMOS.md` | Escenarios límite y lo que falta probar. |
| `06_COBERTURA_DE_PRUEBAS.md` | Qué cubre la suite de 103 tests y qué no. |
| `07_PLAN_DE_REMEDIACION.md` | Orden de corrección y criterios de aceptación. |
| `08_ANEXO_EVIDENCIAS.md` | Salidas exactas, referencias y sondas. |
| `09_VERIFICACION_EJECUTADA.md` | Comandos y resultados finales. |
| `tools/` | Runner, sondas y SQL de invariantes. |

## Ejecución

```powershell
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-16_cuarta_auditoria\tools\run_audit.ps1
```

El runner ejecuta `flutter analyze --no-pub`, la suite base y las sondas de esta carpeta. Las sondas usan `AppDatabase.databasePathOverride` y un directorio temporal; nunca abren la base real.

## Seguridad

- `AuditHarness.reset()` crea `%TEMP%/rondon_audit4_*`.
- No se modificó código de producción ni tests existentes en esta revisión.
