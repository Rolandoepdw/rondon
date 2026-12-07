# Hallazgos medios (P2)

Estos hallazgos no siempre corrompen datos, pero afectan la confiabilidad, el rendimiento o la capacidad del administrador de corregir errores.

---

## R-21 · No hay reapertura de auditoría, borrado de turno ni corrección de ledger

**Ubicación:** `shift_editor_sheet.dart:190-198` (la UI lo anuncia como “siguiente iteración”), `shift_repository_impl.dart:335-337` (auditoría terminal) y ausencia de métodos `deleteShift` / `reopenAudit` / `deleteLedger`.

**Síntoma:** una vez auditado, el turno es de solo lectura. No se puede corregir una falta mal marcada, un refuerzo equivocado ni un ajuste de puntos. Tampoco se puede borrar un turno generado por error. La única salida es tocar SQLite a mano.

**Impacto:** errores irreversibles; operación real sin margen de corrección; el ledger pierde credibilidad.

**Recomendación:** implementar un flujo de reapertura con reversión contable (asientos compensatorios), permisos y motivo; o permitir “anular turno” con auditoría de quién/cuándo/por qué.

**Test:** auditar → reabrir → corregir → verificar ledger y estado; doble reapertura.

---

## R-22 · “Eliminar vecino” está en la UI pero la FK lo bloquea en cuanto tiene historial

**Ubicación:** `neighbor_detail_page.dart:103-123` (`_showDeleteConfirmation`), `neighbor_repository_impl.dart:87-97` (`deleteNeighbor`) y FKs `shift_assignments.neighbor_id` / `balance_ledger_records.neighbor_id` con `ON DELETE RESTRICT`.

**Síntoma:** la ficha ofrece un botón de eliminar con confirmación “irreversible”. En cuanto el vecino tiene una asignación, un ledger o un change log, SQLite rechaza el borrado y se devuelve `DatabaseFailure` con el mensaje crudo. La ficha no explica que el bloqueo es por historial ni ofrece la alternativa correcta (`is_active = 0`).

**Impacto:** el usuario cree que la app está rota; riesgo de que alguien “limpie” historial para poder borrar; experiencia confusa.

**Recomendación:** renombrar a “Dar de baja” y usar `is_active = false`; si se permite borrado real, hacerlo solo cuando no hay historial y mostrar un mensaje claro. Añadir un test de UI con vecino con historial.

---

## R-23 · Notificaciones y estado `EN_CURSO` son código muerto

**Ubicación:** `core/services/notification_service.dart:9-44` solo inicializa Android y `showLocalNotification` no se llama desde ningún sitio; `app_settings.notification_time_*` solo se lee/escribe en Settings. `ShiftStatus.enCurso` (`scheduled_shift.dart:8`) no se asigna en ningún flujo.

**Síntoma:** la pantalla de Ajustes promete “Aviso de la mañana/noche” y guarda horarios, pero no hay scheduler, ni permisos de notificación, ni job que envíe nada. `EN_CURSO` aparece en la leyenda y en los badges, pero ningún turno llega a ese estado.

**Impacto:** funcionalidad anunciada que no existe; falsa sensación de cobertura; deuda de producto.

**Recomendación:** implementar notificaciones locales programadas (con zona horaria y permisos Android 13+) o quitar la sección de Ajustes; implementar transición `PLANIFICADO → EN_CURSO → AUDITADO` o eliminar el estado.

---

## R-24 · Consultas N+1 y falta de índice en el ledger

**Ubicación:** `shift_repository_impl.dart:33-57` (por cada turno: asignaciones + plantilla), `get_replacement_candidates.dart:52-78` (por cada vecino: última fecha + ventana de descanso), `base_squad_repository_impl.dart:15-46` (por cada cuadrilla: miembros) y `app_database.dart` (no hay índice en `balance_ledger_records(neighbor_id)`).

**Síntoma:** generar 365 días con 3 plantillas puede implicar ~2.000 consultas secuenciales solo para leer lo existente; abrir el editor carga ±60 días con otro N+1; el historial de ledger escanea la tabla. En SQLite/FFI de escritorio puede notarse; en móvil puede congelar la UI.

**Impacto:** lentitud, ANR, timeouts y mala experiencia en rangos largos.

**Recomendación:** consultas batch con `IN`/joins, mapas en memoria, índices en `balance_ledger_records(neighbor_id)` y `(scheduled_shift_id)`, y medir con `Stopwatch`/`EXPLAIN QUERY PLAN`. Añadir un test de rendimiento con umbral.

---

## R-25 · El sembrado no es atómico: primero vacía y luego inserta en otra transacción

**Ubicación:** `database_seeder.dart:10-36` (`load` llama `clearDatabase()` y después abre una transacción) y `41-53` (`clearDatabase` en su propia transacción).

**Síntoma:** si el sembrado falla a mitad (datos inválidos, disco lleno, excepción), la base ya quedó vacía y la transacción de inserción se revierte. El usuario pierde todo y no queda un escenario consistente.

**Impacto:** pérdida de datos en una operación que debería ser atómica; demo rota.

**Recomendación:** una sola transacción que borre e inserte; o crear una base temporal, sembrarla y sustituirla atómicamente. Añadir test que simule un fallo de inserción y verifique que los datos previos siguen.

---

## R-26 · Migraciones frágiles: v1→v2 rota y v2→v3 borra asignaciones duplicadas

**Ubicación:** `app_database.dart:50-95`. En `oldVersion < 2` se dropean seis tablas pero **no** `app_settings`, y luego `_createDB` ejecuta `CREATE TABLE app_settings` → “table already exists”. En `oldVersion < 3` se conserva `MIN(rowid)` de cada duplicado y se borran los demás; con `ON DELETE CASCADE`, las asignaciones de los turnos borrados desaparecen.

**Síntoma:** una base v1 (si existiera) no puede migrar. Una base v2 con duplicados pierde las asignaciones de los turnos descartados, no necesariamente los peores. No hay tests de migración.

**Impacto:** fallo de arranque o pérdida silenciosa de asistencia en upgrades.

**Recomendación:** `DROP TABLE IF EXISTS app_settings` en v1→v2 (o crear con `IF NOT EXISTS`), migración de duplicados que consolide asignaciones/ledger en el turno conservado, y tests con bases v1/v2/v3 reales.

---

## R-27 · El trigger de UPDATE de ledger no ajusta al vecino anterior si cambia `neighbor_id`

**Ubicación:** `app_database.dart:229-233`:

```sql
UPDATE neighbors SET balance = balance - OLD.delta + NEW.delta WHERE id = NEW.neighbor_id;
```

**Síntoma:** si un registro de ledger se mueve de un vecino a otro, solo se actualiza el nuevo; el anterior conserva el delta viejo. La app no expone esa operación hoy, pero el esquema lo permite y cualquier importación/administración futura lo romperá.

**Impacto:** drift de balance, exactamente el invariante que los triggers pretenden proteger.

**Recomendación:** trigger que, si `OLD.neighbor_id != NEW.neighbor_id`, reste `OLD.delta` al viejo y sume `NEW.delta` al nuevo; test de UPDATE de `neighbor_id`.

---

## R-28 · `created_at` es UTC pero se parsea como hora local

**Ubicación:** `app_database.dart` usa `DEFAULT (datetime('now'))`, que es UTC sin `Z`. `neighbor_repository_impl.dart:154` hace `DateTime.parse(map['created_at'])`, y Dart interpreta una cadena sin zona como local. La UI (`neighbor_detail_page.dart:381-384`) la formatea directamente.

**Síntoma:** en España (UTC+1/+2) el historial muestra una hora anterior a la real. En esta máquina UTC el desfase es 0, pero el bug es latente.

**Impacto:** fechas de movimientos incorrectas; confusión al auditar.

**Recomendación:** guardar ISO-8601 con `Z` (`strftime('%Y-%m-%dT%H:%M:%SZ','now')`) y parsear con `DateTime.parse(...).toLocal()`, o guardar epoch millis. Test con `TZ` distinta de UTC.

---

## R-29 · Un `swap` puede meter a un vecino inactivo en el turno

**Ubicación:** `shift_repository_impl.dart:860-882`. Para el vecino destino se comprueban descanso y género, pero **no** `is_active`. El origen sí se valida (`670-680`).

**Síntoma:** si un vecino fue desactivado después de ser asignado, un intercambio puede moverlo a otro turno. El resultado tiene una persona inactiva asignada.

**Evidencia:** `INACTIVE-SWAP codes=[]` en `probe_more_findings_test.dart`.

**Impacto:** la planificación vuelve a incluir a alguien dado de baja; reportes y auditoría inconsistentes.

**Recomendación:** validar `is_active` para ambos lados del swap (y para cualquier asignación entrante); si está inactivo, bloquear con `neighborInactive` o exigir reactivación.

---

## R-30 · Agregar por encima del cupo es blando; mover a un turno lleno es duro

**Ubicación:** `shift_repository_impl.dart:731-766` (`add` no comprueba cupo; `move` sí) y `1220-1244` (`_checkCoverage` marca el exceso como blando).

**Síntoma:** se puede dejar un turno con 4/3 personas con un override y motivo; sin embargo, mover a un turno lleno se bloquea como duro. La misma situación (superar cupo) tiene severidades distintas según la operación.

**Impacto:** reglas inconsistentes; el administrador no sabe qué está permitido; se pueden crear turnos sobrecargados.

**Recomendación:** decidir una política única: cupo duro para todas las operaciones, o blando con override para todas. Si se permite sobrecupo, que sea una acción explícita y visible.

---

## R-31 · `getReplacementCandidates` oculta errores de la última fecha

**Ubicación:** `get_replacement_candidates.dart:57-65`:

```dart
final lastDate = lastDateEither.getOrElse(() => null);
...
if (restConflict.getOrElse(() => true)) continue;
```

**Síntoma:** un fallo de base al leer la última fecha se convierte en `null` (“sin guardias previas”) y el candidato sigue; un fallo en la ventana de descanso se convierte en “tiene conflicto” y se descarta. El usuario ve una lista incompleta o mal ordenada sin saber que hubo un error.

**Impacto:** decisiones de sustitución con datos silenciosamente incompletos.

**Recomendación:** propagar el `Left` y mostrar error; no mezclar “sin datos” con “error”. Test con repositorio que devuelve `Left`.

---

## R-32 · La ficha del vecino puede mostrar cuadrilla obsoleta y ocultar errores de ledger

**Ubicación:** `neighbor_detail_page.dart:297-307` usa `context.read<BaseSquadsCubit>().state` dentro del `build`, pero el widget solo escucha `NeighborsCubit` (`35-55`). `309-403` muestra “Sin movimientos” cuando el historial está vacío, sin distinguir un error. El borrado no muestra el fallo en la ficha.

**Síntoma:** si la carga de cuadrillas termina después de la última emisión de vecinos, el nombre de la cuadrilla queda “Ninguna” hasta otro rebuild. Un error de ledger se ve como historial vacío. Un borrado bloqueado no explica el motivo.

**Impacto:** información incorrecta o ausente en la pantalla de detalle.

**Recomendación:** usar `BlocBuilder`/`context.watch` para `BaseSquadsCubit`; separar `ledgerError` de “vacío”; mostrar el error de borrado con una explicación de historial.

---

## R-33 · Ajustes ignora fallos de escritura y no recarga tras sembrar

**Ubicación:** `settings_page.dart:98-102` (`setAllowUnderQuota` sin comprobar `Either`), `226-230` (minDays), `263-275` (horas) y `180-186` (`_refreshAllCubits` no recarga `_loadSettings`).

**Síntoma:** si la escritura falla, la UI actualiza el valor local igualmente y muestra un ajuste que no está en la base. Tras cargar un escenario, `DatabaseSeeder.load` resetea `app_settings` pero la página mantiene los valores viejos.

**Impacto:** configuración mostrada ≠ configuración real; decisiones equivocadas.

**Recomendación:** comprobar `Either`, revertir/mostrar error, y llamar `_loadSettings()` después de sembrar/vaciar.

---

## R-34 · El calendario conserva el día seleccionado al cambiar de mes

**Ubicación:** `calendar_page.dart:151-165` (`onDaySelected`, `onPageChanged`) y `266-271` (`_buildDayPanel` usa `_selectedDay`).

**Síntoma:** al pasar a otro mes, `_selectedDay` sigue siendo el día anterior (a menudo hoy), que no pertenece al rango cargado. El panel lateral muestra “No hay guardias” para un día que no es del mes visible, o muestra datos del mes anterior.

**Impacto:** confusión; parece que el mes está vacío.

**Recomendación:** al cambiar de página, seleccionar el primer día del mes visible (o mantener el día si existe en el rango); cargar el rango del mes seleccionado y no mezclar `selectedDay` con `rangeShifts` de otro mes.

---

## R-35 · Se pueden reescribir turnos pasados sin pasar por auditoría

**Ubicación:** `shift_repository_impl.dart:731-813` no comprueba que la fecha del turno sea pasada; `_evaluateAssignmentChange` solo bloquea `AUDITADO`. `shift_editor_sheet.dart:476-494` permite abrir ±60 días.

**Síntoma:** un turno de hace una semana no auditado se puede editar: agregar, quitar, mover o intercambiar. No hay una regla que obligue a auditar primero. Combinado con R-15, se puede evitar la penalización.

**Impacto:** la asistencia histórica se puede reescribir; el ledger y el turno pueden contar historias distintas.

**Recomendación:** para fechas pasadas, permitir solo auditoría (o un flujo de corrección explícito con motivo y registro visible); bloquear cambios de planificación una vez que la fecha pasó.

---

## Resumen P2

| ID | Tema | Fix mínimo |
|---|---|---|
| R-21 | Sin reapertura/corrección | Flujo de reapertura con reversión. |
| R-22 | Borrado de vecino bloqueado | “Dar de baja” vs borrar. |
| R-23 | Notificaciones/EN_CURSO muertos | Implementar o quitar. |
| R-24 | N+1 / índices | Batch + índices. |
| R-25 | Seed no atómico | Una transacción / swap de BD. |
| R-26 | Migraciones | Tests y consolidación. |
| R-27 | Trigger UPDATE ledger | Ajustar ambos vecinos. |
| R-28 | UTC/local | ISO con Z / epoch. |
| R-29 | Swap inactivo | Validar `is_active`. |
| R-30 | Cupo inconsistente | Política única. |
| R-31 | Errores silenciados | Propagar `Left`. |
| R-32 | Ficha vecino | `watch` + errores. |
| R-33 | Ajustes | Chequear `Either` + recargar. |
| R-34 | Calendario | Selección al cambiar mes. |
| R-35 | Pasado editable | Forzar auditoría. |
