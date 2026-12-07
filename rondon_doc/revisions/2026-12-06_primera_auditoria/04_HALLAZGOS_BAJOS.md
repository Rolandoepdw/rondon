# Hallazgos bajos (P3)

---

## R-36 · Varios tests unitarios solo verifican que el use case delega

**Ubicación:** `../../../test/features/shifts/domain/usecases/audit_shift_attendance_test.dart`, `execute_substitution_test.dart`, y en general los tests con `Mock` que solo hacen `verify(...)`.

**Síntoma:** prueban que el método llama al repositorio con los parámetros, no la regla de negocio. No habría detectado ninguno de los P0/P1 de este informe.

**Recomendación:** convertir esos tests en tests de comportamiento con un repositorio falso o SQLite real; dejar los mocks para la capa de presentación.

**Test:** auditoría parcial, reversión, sustitución con mínimo de activos, etc.

---

## R-37 · Faltan tests de migraciones, triggers de UPDATE/DELETE, Windows y concurrencia

**Ubicación:** `test/integration/*`; no hay test que abra una base v2/v3, que actualice/borre un ledger, que ejecute en Windows ni que emita estados concurrentes.

**Síntoma:** los caminos que más riesgo tienen (migración, trigger de update, path de escritorio, carreras de cubits) no están cubiertos.

**Recomendación:** añadir tests por versión de esquema, tests de trigger con `UPDATE`/`DELETE`, un smoke test Windows y tests de carreras con `Completer`.

---

## R-38 · Orden no determinista en turnos y asignaciones

**Ubicación:** `shift_repository_impl.dart:33-38` (`orderBy: 'date ASC'`), `_getAssignmentsForShift:1272-1280` (sin `ORDER BY`), `shift_template_repository_impl.dart:19-23` (`orderBy: 'display_order ASC'` sin desempate).

**Síntoma:** el orden de las plantillas del mismo día y de los miembros de un turno depende del rowid/plan de SQLite. La UI puede cambiar el orden tras un refresh; la leyenda y los chips bailan.

**Recomendación:** ordenar por `date, display_order, name` y por `full_name` en asignaciones. Añadir índices si hace falta.

---

## R-39 · Las plantillas nuevas nacen con `display_order = 0` y no hay UI para ordenarlas

**Ubicación:** `shift_template_form_page.dart:228` usa `widget.template?.displayOrder ?? 0`; no hay campo de orden en el formulario.

**Síntoma:** todas las plantillas nuevas empatan en 0; el planner las procesa en orden arbitrario. El orden afecta a quién elige primero a los vecinos, así que el reparto puede variar entre instalaciones.

**Recomendación:** asignar `MAX(display_order)+1` al crear, permitir reordenar o usar un desempate estable por nombre/id.

---

## R-40 · El log de cambios manuales es write-only

**Ubicación:** `shift_repository_impl.dart:294-302` y `1028-1041` insertan en `schedule_change_log`; no hay repositorio, consulta ni pantalla que lo lea (solo existe el índice).

**Síntoma:** el “override log” que anuncia el commit no se puede consultar. Los motivos de excepción se guardan pero no se pueden revisar.

**Recomendación:** añadir `getChangeLog` con filtros y una pantalla de historial; o eliminar la tabla si no se va a usar.

---

## R-41 · Faltan operaciones de producto básicas: festivos, saltar noche, borrar turno, backup

**Ubicación:** no existe ningún modelo de festivos/excepciones; no hay `deleteShift`; no hay export/import.

**Síntoma:** el planner genera todos los días para todas las plantillas activas. Si el barrio no patrulla un festivo, hay que auditar un turno vacío o dejarlo en déficit para siempre. No se puede borrar un turno generado por error. No hay backup.

**Recomendación:** modelo de excepciones por fecha/plantilla, borrado de turno con auditoría, y export/import (JSON/SQLite) con verificación.

---

## R-42 · La app abierta cruzando medianoche sigue mostrando “hoy” viejo

**Ubicación:** `shifts_cubit.dart:125-181` calcula `today` solo al llamar `loadDashboard`; `home_page.dart:96-122` usa `DateTime.now()` para el saludo/fecha, pero los datos no se recargan solos.

**Síntoma:** si la app queda abierta de noche, al día siguiente la lista de “Turnos de hoy” y las pendientes siguen siendo las de ayer hasta que el usuario refresca o reinicia.

**Recomendación:** temporizador a medianoche o recarga al recuperar foco; escuchar cambios de día.

---

## R-43 · Filtro “crédito” muerto y copys inconsistentes

**Ubicación:** `neighbors_page.dart:100` define `_NeighborFilter.credit` y `252-270` lo implementa, pero no hay chip que lo seleccione. `seed_scenario.dart:31` dice “24 vecinos” y la semilla tiene 30. `shift_editor_sheet.dart:289` dice “próximos 60 días” aunque carga ±60. `build_reminder_message.dart:21` imprime `null` si falta la plantilla.

**Síntoma:** pequeñas inconsistencias que restan confianza.

**Recomendación:** añadir el chip o eliminar el enum; corregir copys; usar `template?.name ?? 'Turno'` y `startTime ?? '--:--'`.

---

## R-44 · WhatsApp no normaliza el código de país

**Ubicación:** `whatsapp_service.dart:6-11` limpia todo lo que no sea dígito y arma `https://wa.me/$cleanPhone`.

**Síntoma:** un teléfono local como `555-1234` produce `wa.me/5551234`, que no es un número internacional válido. Tampoco se valida longitud ni prefijo.

**Recomendación:** guardar el teléfono en E.164 (`+34...`) o pedir país; validar antes de abrir WhatsApp y mostrar un error claro.

---

## R-45 · Detalles de robustez y mensajes crudos

**Ubicación:** varios.

**Síntoma:**
- `DatabaseFailure(e.toString())` expone mensajes SQLite en inglés en la UI.
- `SettingsPage` usa `int.parse` sobre valores de BD (`settings_page.dart:240-243`) y puede lanzar si el valor está corrupto.
- `NeighborEntity.fromMap` tolera enums desconocidos con `orElse` (male/active) mientras `ShiftStatus.fromString` lanza; política inconsistente.
- `AppLogger` registra nombres completos de vecinos y emite ANSI/emojis en logs de producción.
- `BuildReminderMessage` no escapa nombres con `*`/`_` de WhatsApp.

**Recomendación:** mapear errores a mensajes de dominio, usar `tryParse` con fallback, unificar tolerancia a enums, revisar privacidad de logs y escapar texto de WhatsApp.

---

## Resumen P3

| ID | Tema |
|---|---|
| R-36 | Tests pass-through |
| R-37 | Faltan migraciones/triggers/Windows/concurrencia |
| R-38 | Orden no determinista |
| R-39 | `display_order` 0 |
| R-40 | Change log write-only |
| R-41 | Festivos/borrado/backup |
| R-42 | Medianoche |
| R-43 | Filtro crédito/copys |
| R-44 | WhatsApp E.164 |
| R-45 | Robustez/mensajes/logs |
