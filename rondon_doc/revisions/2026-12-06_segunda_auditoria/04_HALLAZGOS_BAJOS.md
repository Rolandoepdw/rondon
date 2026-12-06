# Hallazgos bajos (P3)

---

## S-17 · El filtro por turno del historial no encuentra un turno borrado

**Ubicación:** `shift_repository_impl.dart:789-792` (`l.shift_id = ? OR l.target_shift_id = ?`).

**Síntoma:** al borrar el turno, ambos IDs quedan `NULL`; `getChangeLog(shiftId: '...')` devuelve 0 filas aunque el log tenga `shift_date` y nombre de plantilla. La pantalla “Ver historial del turno” pierde el contexto.

**Impacto:** baja auditabilidad del borrado.

**Fix:** guardar un identificador de snapshot estable (`shift_snapshot_id`) o filtrar también por fecha + plantilla; test tras borrado.

---

## S-18 · El test de migración v5 usa un esquema incompleto y no cubre v1-v4/v6/v7

**Ubicación:** `test/database/v6_migration_test.dart:22-77` crea `neighbors` solo con `id/full_name` y no crea `shift_assignments`, `base_squads` ni `balance_ledger_records`.

**Síntoma:** la migración pasa porque las consultas del test no tocan esas tablas; una base v5 real con esas tablas y datos no se prueba. Tampoco hay fixtures v2/v3/v4/v6/v7.

**Impacto:** falsa confianza; S-09 (v2→v3) no se detecta.

**Fix:** fixtures reales por versión, con asignaciones/ledger y casos de duplicados; tests de up/down.

---

## S-19 · `dart_test.yaml` describe un modelo de tests que ya no existe

**Ubicación:** `dart_test.yaml:1-3` dice que los tests comparten la base real.

**Síntoma:** el harness ya usa `databasePathOverride` con un directorio temporal. El comentario induce a pensar que ejecutar tests con la app abierta sigue siendo peligroso (ya no debería serlo), y oculta que `concurrency: 1` sigue siendo necesario por el singleton estático.

**Fix:** actualizar el comentario; idealmente permitir concurrencia con bases por archivo.

---

## S-20 · Copy engañoso al borrar una excepción

**Ubicación:** `schedule_exceptions_page.dart:324-325`.

**Síntoma:** “Se volverá a planificar el turno del …”. Borrar la excepción no genera nada; hay que ejecutar “Planificar” manualmente.

**Fix:** “La fecha podrá volver a planificarse la próxima vez que generes el calendario.”

---

## S-21 · WhatsApp no normaliza a E.164

**Ubicación:** `whatsapp_service.dart:6-11`.

**Síntoma:** un teléfono local como `555-1234` produce `https://wa.me/5551234`, que no es un número internacional válido.

**Fix:** guardar `+34...` o pedir país; validar antes de abrir; mostrar error claro.

---

## S-22 · Logs con PII y errores SQLite crudos en la UI

**Ubicación:** `app_logger.dart` (nombres completos en altas), `shift_repository_impl.dart` (`DatabaseFailure(e.toString())`), `settings_page.dart:849-853`.

**Síntoma:** los logs pueden contener nombres/teléfonos; la UI muestra mensajes como `UNIQUE constraint failed: ...` en inglés.

**Fix:** mapear errores a mensajes de dominio; revisar qué PII se loguea; logging estructurado y sin datos personales en producción.

---

## Resumen P3

| ID | Tema |
|---|---|
| S-17 | Filtro por turno tras borrado. |
| S-18 | Fixtures de migración irreales. |
| S-19 | Comentario de `dart_test.yaml`. |
| S-20 | Copy de excepción. |
| S-21 | WhatsApp E.164. |
| S-22 | PII/errores crudos. |
