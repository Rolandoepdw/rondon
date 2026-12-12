# Plan de remediación

## Principios

- Corregir primero lo que corrompe datos históricos o impide ver trabajo pendiente.
- No añadir estados nuevos si una regla existente puede reutilizarse.
- Cada corrección debe venir con un test que falle antes y pase después.
- Mantener las sondas como documentación ejecutable; promoverlas a `test/regression/` cuando se corrijan.

## Orden recomendado

| Orden | Hallazgo | Esfuerzo | Riesgo de no corregir |
|---:|---|---|---|
| 1 | T-01 · consolidación v2 | Medio | Auditoría histórica incompleta y silenciosa |
| 2 | T-02 · recordatorio nocturno | Bajo | Avisos tardíos/innecesarios; pérdida de confianza |
| 3 | T-03 · lista de 200 | Medio | Auditorías antiguas inaccesibles |
| 4 | T-05 · `addException` pasado | Bajo | Contrato inconsistente; datos excepción+turno |
| 5 | T-06 · excepciones solapadas v8 | Bajo | Ambigüedad legacy |
| 6 | T-07 · metadato de backup | Bajo | Compatibilidad engañosa |
| 7 | T-04 · escaneo de pendientes | Medio | Deuda de rendimiento a largo plazo |

## 1. T-01 · Consolidación v2 segura

### Cambio propuesto

En `_consolidateDuplicateShifts`, después de mover asignaciones y ledger:

1. Recolectar las asignaciones del keeper.
2. Si hay alguna `PENDIENTE`:
   - no marcar `AUDITADO`; dejar el turno en `PLANIFICADO`/`REPLANIFICADO` para que aparezca en pendientes, o
   - resolver el pendiente con una regla explícita y documentada.
3. Si el mismo vecino existe en keeper y duplicado:
   - si el keeper está pendiente y el duplicado tiene decisión, copiar `attendance_status` y `balance_impacted`;
   - si ambos tienen decisiones distintas, abortar la migración con un error claro.
4. No mover ledger a una asignación pendiente sin reconciliar la decisión.

### Tests

- v2 con dos vecinos, keeper pendiente + duplicado auditado/presente.
- v2 con mismo vecino y decisión en el duplicado.
- v2 con tres duplicados.
- Invariante SQL `AUDITADO + PENDIENTE` = 0 tras migrar.

### Aceptación

- La migración no deja `AUDITADO + PENDIENTE`.
- La decisión del duplicado se conserva o la migración falla sin escribir.
- `flutter test --no-pub` sigue verde.

## 2. T-02 · Recordatorio nocturno por instante

### Cambio propuesto

En `ReminderScheduleBuilder.build`, para cada día:

1. Calcular la hora del aviso (`at`).
2. Filtrar turnos:
   - `status != AUDITADO`,
   - `shift.endsAt.isAfter(at)` (o al menos `!shift.hasEnded(at)`),
   - opcional: `shift.startsAt` dentro de una ventana nocturna.
3. Si la lista queda vacía, no añadir request.
4. Mantener el ID estable; `scheduleAll` cancela los IDs que ya no se emiten.

### Tests

- `00:00–04:00` + aviso 20:00 → sin request.
- auditado + aviso 20:00 → sin request.
- planificado `20:00–00:00` → request con nombres.
- día mixto → solo nombres del turno vigente.
- reprogramar tras auditar → request eliminado.

### Aceptación

La sonda `probe_reminder_evening_test.dart` debe imprimir listas vacías para `ended_morning` y `audited_only`.

## 3. T-03 · Paginación de “Ver todas”

### Cambio propuesto

- Añadir `offset` al estado del cubit o cargar páginas acumuladas.
- En la hoja, botón “Cargar más” mientras `loaded < total`.
- Mostrar “Mostrando X–Y de N”.
- Alternativa si el volumen es bajo: cargar todas las pendientes bajo demanda, sin límite silencioso.

### Tests

- 260 pendientes: primera página 200, segunda 60.
- El total visible coincide con `pendingAuditTotal`.
- No hay filas duplicadas entre páginas.

### Aceptación

Ninguna pendiente queda inaccesible; el usuario puede llegar a la más antigua.

## 4. T-05 · Validación única de fecha de excepción

### Cambio propuesto

- Extraer `_validateFutureDate(DateTime date, DateTime now)`.
- Llamarlo desde `addException`, `previewCleanup` y `createExceptionWithCleanup`.
- Si `addException` es solo para tests, hacerlo explícito (comentario o método de test).

### Tests

- `addException` ayer/hoy → `Left`.
- `createExceptionWithCleanup` ayer/hoy → `Left` y sin cambios.
- Futuro → `Right`.
- Invariante excepción + turno existente = 0.

## 5. T-06 · Limpiar solapamientos en v9

### Cambio propuesto

- En `_migrateV9`, agrupar por `date` y detectar global + específicos.
- Conservar el alcance que decida producto (probablemente el global) y borrar el resto.
- Recién después crear el índice único.
- Añadir test de migración v8 con ambos alcances.

### Aceptación

No hay fechas con global y específico a la vez.

## 6. T-07 · Metadato de backup real

### Cambio propuesto

- Usar `await db.getVersion()` en `createBackup` para `schemaVersion`.
- O actualizar la constante a 9 y añadir un test que la compare con `AppDatabase` version.
- Mantener `_validatePayload` rechazando versiones superiores a la de la app.

### Aceptación

Un backup de la app v9 declara 9; un backup v8 se sigue restaurando.

## 7. T-04 · Filtro temporal en SQL

### Cambio propuesto

- Añadir `ends_at` calculado o comparar fecha+hora en SQL, incluyendo el caso fin < inicio.
- Devolver `total` y página en una sola consulta o dos consultas indexadas.
- Evitar materializar todas las filas en Dart.

### Aceptación

- El conteo y la página no dependen de recorrer todo el histórico en Dart.
- Prueba de rendimiento con 2,000+ turnos.

## Verificación final

```powershell
flutter analyze --no-pub
flutter test --no-pub
powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-12_tercera_auditoria\tools\run_audit.ps1
```

Además, ejecutar `tools/sql/invariant_checks.sql` sobre una copia de una base real y confirmar que las consultas marcadas como “debe devolver 0” lo hacen.

## Lo que no se propone

- No reescribir la migración v2 completa si una reconciliación local resuelve el estado.
- No añadir una librería de paginación si un `offset` simple alcanza.
- No cambiar el formato de backup; solo el metadato y los backfills existentes.
- No tocar la suite actual para “hacerla pasar”; añadir casos nuevos.
