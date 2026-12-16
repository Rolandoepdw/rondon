# Respuesta del agente · Tercera auditoría

## Veredicto

Se corrigieron los **siete hallazgos T-01..T-07** con tests de regresión. Además se blindó la creación de backups contra colisiones de nombre cuando dos copias se generan en el mismo instante, detectado durante la verificación de la suite. La suite pasa con **103 tests**, `flutter analyze` está limpio, las **7 sondas** de la revisión muestran el comportamiento corregido y el build/run Windows release fue verificado.

## Estado por hallazgo

| ID | Estado | Cambio |
| :--- | :--- | :--- |
| T-01 | FIXED | `_consolidateDuplicateShifts` reconcilia asignaciones y ledger: si el keeper está `PENDIENTE` y el duplicado tiene decisión, transfiere la decisión y marca `balance_impacted`; si ambos tienen decisiones incompatibles aborta con rollback; solo conserva `AUDITADO` si no quedan `PENDIENTE`, y si quedan recalcula cobertura (`REPLANIFICADO`/`DEFICIT_OPERATIVO`). |
| T-02 | FIXED | `ReminderScheduleBuilder` filtra el aviso nocturno por `status != AUDITADO` y `endsAt.isAfter(at)`. Un turno `00:00–04:00` o auditado ya no genera aviso a las 20:00; un día mixto solo incluye el turno vigente. Al reprogramar tras auditar, el coordinador ya no emite el aviso nocturno. |
| T-03 | FIXED | La hoja “Ver todas” es paginada: carga de 100 en 100 con `offset` acumulado, deduplicación por id, texto “Mostrando 1–N de total” y botón “Cargar más” mientras falten filas. Test de widget con 260 pendientes recorre 100 + 100 + 60 y alcanza la más antigua. |
| T-04 | FIXED | El filtro de fin se evalúa en SQL para turnos del mismo día y cruzan medianoche; se devuelve total y página con `LIMIT/OFFSET` e hidratación por lote, sin recorrer el histórico en Dart. Test con 2.200 turnos y caso de madrugada/en curso. |
| T-05 | FIXED | `_futureDateError` es la única validación de fecha y se aplica en `addException`, `createExceptionWithCleanup` y `_preview`. Ayer/hoy devuelve `Left` sin insertar excepción ni tocar turnos; futuro sigue funcionando. |
| T-06 | FIXED | `_migrateV9` conserva la excepción global y elimina las específicas solapadas de la misma fecha antes de deduplicar alcances exactos y recrear el índice único. Test con fixture v8 real y sonda muestran solo la fila global. |
| T-07 | FIXED | El backup etiqueta `schemaVersion` con `PRAGMA user_version` real de la base; la restauración valida contra la versión real. Test verifica `schemaVersion == 9`, restauración de backup v8 con defaults y rechazo de schema 10 sin modificar datos. |
| Extra | FIXED | Los archivos de backup se reservan con creación exclusiva y sufijo ante colisión; test con reloj fijo demuestra que dos copias en el mismo instante no se pisan. |

## Archivos principales tocados

- `lib/database/app_database.dart`: reconciliación v2 y limpieza de solapamientos v9.
- `lib/features/notifications/domain/reminder_schedule.dart`: relevancia del aviso nocturno.
- `lib/features/shifts/data/repositories/shift_repository_impl.dart`: pendientes en SQL y paginación.
- `lib/features/shifts/presentation/cubit/shifts_cubit.dart` y `home_page.dart`: paginación de la hoja de pendientes.
- `lib/features/shifts/data/repositories/schedule_exception_repository_impl.dart`: validación única de fecha futura.
- `lib/core/services/backup_service.dart`: metadato real de schema y reserva exclusiva de nombres.
- Tests nuevos/actualizados: `v2_migration_test.dart`, `v9_migration_test.dart`, `pending_audits_query_test.dart`, `pending_audits_sheet_test.dart`, `reminder_schedule_test.dart`, `reminder_coordinator_integration_test.dart`, `temporal_boundary_integration_test.dart`, `v6_product_decisions_integration_test.dart`.

## Verificación

- `flutter analyze --no-pub`: **No issues found!**
- `flutter test --no-pub`: **103 tests, All tests passed!**
- `flutter test --no-pub rondon_doc/revisions/2026-12-12_tercera_auditoria/tools/probes`: **7 tests, All tests passed!**
- Resultados de las sondas:
  - T-01: `V2 audited_with_pending=[]` y `SAME audited_with_pending=[]`; decisiones conservadas en `keep` y ledger movido.
  - T-02: `EVENING ended_morning=[]`, `EVENING audited_only=[]`, `EVENING overnight` con un aviso a las 20:00.
  - T-03/T-04: `PENDING total=260`, segunda página de 60 con offset.
  - T-05: `PAST addException right=false`, `bypassed=false`, `cleanupBlocked=true`, `exceptions=[]`.
  - T-06: `OVERLAP version=9 rows=[{id: global, ...}]`.
  - T-07: `dbVersion=9 payloadSchema=9`; el restore no pisa el archivo original y quedan 2 backups.
- `flutter build windows --release --no-pub`: **Built `build/windows/x64/runner/Release/rondon.exe`**.
- Arranque release con `APPDATA` temporal: proceso vivo, `rondon.db` creado (163840 bytes), proceso detenido y temporal eliminado.

## Deuda restante

- S-18: siguen faltando fixtures completos v1, v3, v4, v6 y v7; se añadieron v8→v9 y se amplió v2 con duplicados.
- S-22: mapeo global de errores SQLite a mensajes de dominio y revisión de PII restante.
- QA manual de notificaciones (aparición visual del toast) y plataformas Android/iOS/Linux sin dispositivo en esta máquina.
