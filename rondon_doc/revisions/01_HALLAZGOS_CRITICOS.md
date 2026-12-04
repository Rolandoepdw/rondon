# Hallazgos críticos (P0)

Cada hallazgo incluye ubicación, síntoma, evidencia reproducible, impacto y recomendación. Las salidas exactas están en `08_ANEXO_EVIDENCIAS.md` y se regeneran con `tools/run_review.ps1`.

---

## R-01 · Un conflicto de mismo día puede quedar oculto por una advertencia de descanso

**Severidad:** P0 · Crítico  
**Ubicación:** `lib/features/shifts/data/repositories/shift_repository_impl.dart:1140-1185` (`_checkNeighborAvailability`), usado por `_evaluateAssignmentChange` en `834-858` y `860-882`.

### Síntoma

`_checkNeighborAvailability` recorre las filas de turnos del vecino y **retorna en la primera violación**. Si la primera fila es un turno a 1 día (violación blanda de descanso) y más abajo hay un turno el mismo día objetivo (violación dura `sameDayConflict`), la función devuelve solo la blanda. El editor muestra “Requiere una excepción”, el administrador escribe un motivo y el cambio se aplica. El resultado es una persona asignada a dos turnos el mismo día.

No hay `ORDER BY` en la consulta (`1150-1160`), así que el orden depende de SQLite/rowid: el bug es **no determinista**, lo que lo hace peor de diagnosticar.

### Evidencia

```text
HIDDEN-SAMEDAY codes=[RuleViolationCode.restPeriod:hard=false]
HIDDEN-SAMEDAY applied=true
HIDDEN-SAMEDAY assignments=[same-day, target]
```

Reproducción: `tools/probes/probe_more_findings_test.dart` → “same-day conflict can be hidden behind a soft rest warning”.

### Impacto

- Doble reserva real de una persona.
- La regla dura de “una persona, un turno por día” deja de cumplirse.
- El override queda registrado como si solo fuera descanso, ocultando la gravedad.
- Puede contaminar auditorías y balances: dos turnos el mismo día, dos asistencias.

### Recomendación

1. No retornar en la primera violación: recorrer todas las filas y acumular, separando duras y blandas.
2. Detectar el mismo día con una consulta dedicada (`EXISTS`) antes de evaluar descanso, o priorizar siempre las duras.
3. Añadir un test que tenga **una fila blanda antes de la dura** y verifique `hasHardViolation == true` y `applied == false` incluso con `allowOverride`.
4. Como defensa en profundidad, añadir un índice único parcial o trigger que impida dos asignaciones efectivas por vecino/fecha (ver R-13 y SQL de invariantes).

### Test que falta

- `changeAssignment` / `evaluateAssignmentChange`: vecino con turno el mismo día + turno a 1 día; orden de inserción que ponga primero el blando.
- Variante `swap` con el vecino destino en la misma situación.

---

## R-02 · Editar un vecino pisa el balance que mantienen los triggers

**Severidad:** P0 · Crítico  
**Ubicación:** `lib/features/neighbors/domain/entities/neighbor.dart:77-89` (`toMap` incluye `balance`), `lib/features/neighbors/data/repositories/neighbor_repository_impl.dart:70-85` (`updateNeighbor` escribe el mapa completo) y `lib/features/neighbors/presentation/pages/neighbor_form_page.dart:178-201` (usa el `balance` de la entidad cargada).

### Síntoma

El balance se mantiene por triggers a partir de `balance_ledger_records`, pero también se guarda materializado en `neighbors.balance`. `updateNeighbor` escribe el mapa completo, incluido `balance`, desde una entidad que puede estar obsoleta. Si entre la carga y el guardado hubo una auditoría, una sustitución o un ajuste, el valor viejo pisa el correcto.

### Evidencia

```text
STALE-BALANCE afterLedger=-1
STALE-BALANCE afterEdit=0 ledgerSum=-1
```

Reproducción: `tools/probes/probe_core_findings_test.dart` → “editing a neighbor overwrites the trigger-maintained balance”.

### Impacto

- El balance del vecino deja de coincidir con la suma del ledger.
- Se pierden puntos de deuda o crédito sin ningún registro.
- A partir de ahí, la priorización por equidad del planner y las decisiones de sustitución usan datos falsos.
- El invariante `neighbors.balance == SUM(ledger.delta)` se rompe y no hay reparación automática.

### Recomendación

1. **No escribir `balance` en `updateNeighbor`**. Usar un mapa explícito con solo los campos editables (`full_name`, `phone`, `gender`, `operational_profile`, `base_squad_id`, `is_active`, `notes`).
2. Eliminar `balance` de `NeighborEntity.toMap` o separar `toInsertMap` / `toUpdateMap`.
3. Considerar que `balance` sea siempre derivado (`SUM(delta)` o vista) y no una columna materializada; si se mantiene por rendimiento, que sea de solo lectura para la aplicación.
4. Añadir un test de regresión: cargar entidad → insertar ledger → editar con la entidad vieja → verificar que el balance sigue siendo el del ledger.
5. Añadir una comprobación de arranque o de integridad que repare/loguee el drift (ver `tools/sql/invariant_checks.sql`, consulta 1).

### Test que falta

- Edición de vecino después de una auditoría.
- Edición de vecino después de una sustitución.
- Edición concurrente desde dos pantallas.

---

## R-03 · Una sustitución puede romper el mínimo de activos o el déficit permitido

**Severidad:** P0 · Crítico  
**Ubicación:** `lib/features/shifts/data/repositories/shift_repository_impl.dart:117-316` (`executeSubstitution`), en particular `158-245` (validaciones del sustituto) y `304-310` (status final).

### Síntoma

Cuando hay sustituto, `executeSubstitution` valida existencia, actividad, género `FEMALE_ONLY`, no duplicado y descanso. **No valida la cobertura resultante**: ni `target_quota`, ni `min_active_profiles`, ni `allow_under_quota`. Calcula el status final con `_coverageStatus` y lo guarda como `DEFICIT_OPERATIVO`, pero la operación ya se aplicó. La comprobación de `allow_under_quota` solo existe cuando `substituteNeighborId == null` (`236-245`).

### Evidencia

Con `allow_under_quota = 0`, turno de cupo 3 y mínimo 2 activos, se sustituye un activo por un apoyo:

```text
SUB-BREAKS-MINACTIVE isRight=true
SUB-BREAKS-MINACTIVE status=ShiftStatus.deficitOperativo active=1 effective=2
```

Reproducción: `probe_core_findings_test.dart` → “substitution can break the minimum of active profiles”.

### Impacto

- Se salta una regla de seguridad declarada como obligatoria.
- El turno queda en déficit aunque la configuración prohíbe operar con déficit.
- La UI muestra “Sustitución confirmada” y el problema solo se ve después.
- Es especialmente grave si el perfil de apoyo no puede cubrir el rol activo.

### Recomendación

1. Calcular la cobertura resultante **antes** de aplicar, con la misma lógica de `_coverageStatus` pero en memoria.
2. Si `allow_under_quota == false`, exigir que el resultado cumpla cupo y mínimo de activos; si no, devolver `UnderQuotaNotAllowedFailure` o una violación específica.
3. Si `allow_under_quota == true`, permitir el déficit pero registrar el motivo/impacto.
4. No confiar en el `effectiveProfile` que envía la UI: recalcularlo desde el vecino y la plantilla (ya se hace) y usarlo para la comprobación.
5. Test: sustituir activo por apoyo con mínimo 2; verificar bloqueo con `allow_under_quota=0`.

### Test que falta

- Sustitución que mantiene cupo pero baja el mínimo de activos.
- Sustitución que deja el turno bajo cupo.
- Sustitución con sustituto inactivo, género incompatible, ya asignado, en descanso, auditado.

---

## R-04 · La base de datos de escritorio vive en `.dart_tool` y los tests borran la base real

**Severidad:** P0 · Crítico  
**Ubicación:** `lib/database/app_database.dart:31-48` (`getDatabasesPath()` + `rondon.db`), `dart_test.yaml:1-3` (reconoce que los tests comparten la persistencia real), `test/support/db_harness.dart:12-17` y todos los `setUp` de integración que llaman `deleteDatabase`.

### Síntoma

En escritorio, `sqflite_common_ffi` implementa `getDatabasesPath()` como `absolute(join('.dart_tool', 'sqflite_common_ffi', 'databases'))`, relativo al directorio de trabajo. En una app Windows instalada en `Program Files` eso puede no ser escribible; ejecutada desde otra carpeta, los datos quedan en un lugar inesperado y `.dart_tool` se puede borrar con `flutter clean`. Peor aún: los tests de integración **borran esa misma base**.

Con la app abierta, `deleteDatabase` no puede borrar el archivo, pero no lanza: la suite sigue y opera sobre la base viva. En esta revisión, con la app `rondon` en ejecución:

- `assignment_change_integration_test.dart`: 12 fallos por `UNIQUE constraint failed: shift_templates.id`.
- `substitution_and_audit_integration_test.dart`: 2 fallos por la misma razón.
- Total: 25 OK / 14 fallos.
- En una copia limpia (otra ruta): 39/39 OK.

### Evidencia

```text
dbPath=C:\Rolando\AProjects\rondon\.dart_tool\sqflite_common_ffi\databases
exists-before=true
exists-after-global-delete=true
rows=7   ← datos de la app real tras intentar borrar
```

Y la suite real:

```text
+25 -14: Some tests failed.
```

### Impacto

- Riesgo de pérdida de datos reales al ejecutar tests.
- Suite no confiable: pasa o falla según si la app está abierta.
- En producción, datos en una carpeta que puede borrarse o no ser escribible.
- Sin backup/export (R-42), la pérdida es definitiva.

### Recomendación

1. Resolver la ruta de datos con `path_provider` (`getApplicationSupportDirectory`) o una carpeta explícita en `AppData`/`Documents`; no usar `getDatabasesPath()` de ffi en escritorio.
2. Hacer inyectable la ruta/base en `AppDatabase` (constructor o factoría) para que los tests usen un directorio temporal o `inMemoryDatabasePath`.
3. Cambiar el harness de tests para crear una base por archivo de test en `Directory.systemTemp`; nunca borrar la ruta de la app.
4. Añadir un test que verifique que la ruta de producción no está bajo `.dart_tool`.
5. Mientras se corrige, `tools/run_review.ps1` ya aísla la suite en una copia temporal.

### Test que falta

- Test de ruta de base de datos por plataforma.
- Test de que la suite no toca `getDatabasesPath()` de la app.
- Test de arranque con carpeta no escribible (simulable con un path inválido).

---

## R-05 · Una auditoría parcial bloquea asignaciones para siempre

**Severidad:** P0 · Crítico  
**Ubicación:** `lib/features/shifts/data/repositories/shift_repository_impl.dart:319-426` (`auditShiftAttendance`), `349-411` (recorrido del mapa) y `413-420` (marca `AUDITADO`).

### Síntoma

`auditShiftAttendance` recibe un `Map<String, AttendanceStatus>`. Recorre solo las entradas del mapa; si una asignación del turno no está en el mapa, se ignora. Al final marca el turno como `AUDITADO`. La asignación omitida queda `PENDIENTE` y, como la auditoría es terminal (`335-337`), ya no se puede auditar de nuevo ni editar (`_evaluateAssignmentChange` bloquea turnos auditados). Queda bloqueada para siempre, sin impacto en el ledger.

Además, si el mapa trae explícitamente `PENDIENTE`, el `continue` de `352` la salta y el turno igual se cierra.

### Evidencia

```text
PARTIAL-AUDIT auditRight=true
PARTIAL-AUDIT status=ShiftStatus.auditado assignments=[n1:AttendanceStatus.presente, n2:AttendanceStatus.pendiente]
PARTIAL-AUDIT secondRight=true
```

Reproducción: `probe_core_findings_test.dart` → “partial audit locks pending assignments forever”.

### Impacto

- Asignaciones huérfanas e incorregibles.
- Balances que nunca reflejan la ausencia/presencia de esas personas.
- El turno aparece auditado y la UI lo trata como cerrado.
- Puede ocurrir por una asignación añadida mientras la página de auditoría estaba abierta (el mapa se construyó con datos viejos).

### Recomendación

1. Antes de marcar `AUDITADO`, verificar que **todas** las asignaciones del turno tienen una decisión distinta de `PENDIENTE` en el mapa.
2. Si falta alguna, devolver `ValidationFailure` con la lista de personas sin auditar; no cerrar.
3. Rechazar explícitamente valores `PENDIENTE` en el mapa de auditoría.
4. Hacer la comprobación y el cierre dentro de la misma transacción (ya lo está la escritura, pero la lectura inicial no).
5. Test: dos asignaciones, mapa con una sola; verificar `Left` y que el turno sigue sin auditar.

### Test que falta

- Auditoría parcial (una, varias, mapa vacío).
- Asignación añadida entre la carga de la página y el guardado.
- Mapa con `PENDIENTE` explícito.

---

## R-06 · Cambiar una falta penalizada a presente no devuelve el punto

**Severidad:** P0 · Crítico  
**Ubicación:** `lib/features/shifts/data/repositories/shift_repository_impl.dart:363-410`. La condición `isAlreadyImpacted` evita insertar cualquier ledger nuevo, pero no compensa el existente.

### Síntoma

Una sustitución penaliza al original con `balance_impacted = 1`. Si luego, en la auditoría, el administrador corrige a “presente” (porque la persona sí llegó o porque pulsó mal), el sistema:

- Actualiza `attendance_status` a `PRESENTE`.
- Se salta la inserción de ledger porque `balance_impacted` ya es 1.
- Deja el `-1` de la sustitución.

No hay asiento de reversión ni forma de corregirlo.

### Evidencia

```text
AUDIT-REVERSAL substitutionRight=true
AUDIT-REVERSAL afterSubstitution=-1
AUDIT-REVERSAL auditRight=true
AUDIT-REVERSAL afterAudit=-1 attendance=[n1:AttendanceStatus.presente, n2:AttendanceStatus.presente]
```

Reproducción: `probe_more_findings_test.dart` → “changing a penalized absence to present does not return the point”.

### Impacto

- Puntos incorrectos e irreversibles.
- El historial muestra a la persona como presente pero con deuda.
- La auditoría deja de ser una foto fiable de la realidad.
- Cualquier error de clic se convierte en deuda permanente.

### Recomendación

1. Modelar el ledger como **append-only con asientos compensatorios**: si se cambia una falta a presente, insertar un `+1` con razón de corrección (o revertir el `-1` original y registrar el motivo).
2. Alternativa: no penalizar en la sustitución; penalizar/recompensar solo al cerrar la auditoría. La sustitución solo cambia la asignación.
3. Si se mantiene la penalización anticipada, implementar una tabla de impactos por asignación (`ledger_effect`) que permita revertir exactamente.
4. Añadir test de reversión en ambos sentidos (falta→presente, presente→falta).

### Test que falta

- Sustitución → auditoría con original presente.
- Auditoría con falta y luego reapertura/corrección (requiere R-21).
- Refuerzo presente → falta antes de cerrar.

---

## R-07 · Se puede auditar un turno antes de que termine

**Severidad:** P0 · Crítico  
**Ubicación:** `lib/features/shifts/data/repositories/shift_repository_impl.dart:338-345`. Solo se compara `shift.date` con la fecha de hoy.

### Síntoma

La única comprobación es “no auditar una guardia futura”. Un turno de hoy con horario 23:59–04:00 se puede auditar a las 10:00 de la mañana. La UI de Home muestra el botón “Auditar” para los turnos de hoy sin mirar la hora. El modelo no guarda un instante de inicio/fin, solo una fecha.

### Evidencia

```text
EARLY-AUDIT now=2026-12-04T10:05:56.360577 right=true balance=-1
```

Turno de hoy 23:59–04:00, auditado a las 10:05; la falta se registra y el balance baja antes de que la guardia exista.

### Impacto

- Asistencias/faltas registradas antes de que ocurran.
- Balances cerrados con información que aún no existe.
- Para turnos que cruzan medianoche, el “día” del turno no coincide con el día en que termina.
- Combinado con R-05/R-06, una auditoría prematura es irreversible.

### Recomendación

1. Guardar `starts_at`/`ends_at` (o calcularlos desde `date` + `start_time`/`end_time` con manejo de cruce de medianoche).
2. Permitir auditar solo después de `ends_at` (con una ventana de gracia configurable).
3. Ocultar/deshabilitar “Auditar” en Home/Calendario hasta que la guardia haya terminado.
4. Definir explícitamente qué significa la fecha de un turno nocturno: ¿día de inicio o día de fin? Documentarlo y usarlo de forma consistente en dashboard, calendario y auditoría.
5. Test con reloj inyectable: antes de `ends_at` → `Left`; después → `Right`.

### Test que falta

- Turno de hoy que empieza en el futuro.
- Turno que cruza medianoche.
- Turno de ayer ya terminado.
- Zona horaria distinta de UTC.

---

## R-08 · Editar una plantilla reescribe el significado de turnos pasados

**Severidad:** P0 · Crítico  
**Ubicación:** `lib/features/shifts/data/repositories/shift_template_repository_impl.dart:65-82` (`updateTemplate` escribe el mapa completo) y lectura de turnos en `shift_repository_impl.dart:46-56` / `_getTemplateById:1297-1305`. El turno guarda solo `shift_template_id`; nombre, horario, cupo, mínimo y género se leen de la plantilla actual.

### Síntoma

Los turnos no guardan una copia de la plantilla. Si se edita el cupo de 1 a 3, un turno pasado auditado con 1 persona pasa a mostrarse como déficit. Si se cambia el nombre, el historial cambia de nombre. Si se cambia `allowed_gender` o `min_active_profiles`, el pasado se reinterpreta con reglas nuevas.

### Evidencia

```text
TEMPLATE-HISTORY before quota=1 deficit=false after quota=3 deficit=true name=Renamed timeline
```

Reproducción: `probe_state_findings_test.dart` → “template edits rewrite the meaning of past shifts”.

### Impacto

- El historial deja de ser inmutable.
- Informes, auditorías y balances pasados se ven distintos sin que haya cambiado la realidad.
- Un turno que estaba correcto aparece como deficitario.
- La configuración de hoy contamina la lectura de ayer.

### Recomendación

1. Guardar en `scheduled_shifts` una **foto** de los campos relevantes de la plantilla en el momento de crear el turno (`template_name`, `start_time`, `end_time`, `target_quota`, `min_active_profiles`, `allowed_gender`) o una versión de plantilla (`shift_template_versions`).
2. Leer el historial desde la foto, no desde la plantilla viva.
3. Al editar una plantilla, aplicar cambios solo a turnos futuros; pedir confirmación explícita si se quiere recalcular.
4. Tests: editar cupo/nombre/género y verificar que un turno auditado pasado no cambia.

### Test que falta

- Cambio de cupo después de auditar.
- Cambio de género después de asignar.
- Desactivar plantilla con turnos futuros.
- Renombrar plantilla con historial.

---

## R-09 · `allow_under_quota` no se aplica en el editor manual

**Severidad:** P0 · Crítico  
**Ubicación:** `lib/features/shifts/data/repositories/shift_repository_impl.dart:1204-1256` (`_checkCoverage`) y `554-600` (`changeAssignment`).

### Síntoma

`_checkCoverage` produce una violación **blanda** tanto si `allowUnderQuota` es `true` (código `targetQuota`, “queda con déficit”) como si es `false` (código `underQuotaNotAllowed`). `changeAssignment` solo bloquea si hay violación dura o si hay blanda y no se permite override. Por tanto:

- Con `allow_under_quota = 1`: retirar a alguien de un turno que queda bajo cupo exige override y motivo.
- Con `allow_under_quota = 0`: exactamente lo mismo.

La configuración cambia el mensaje, no la decisión.

### Evidencia

```text
ALLOWED=true  applied=false
ALLOWED=false applied=false
ALLOWED=false codes=[RuleViolationCode.underQuotaNotAllowed]
```

Reproducción: `probe_core_findings_test.dart` → “under-quota setting does not change manual removal”.

### Impacto

- El administrador no puede confiar en la configuración.
- La UI muestra “Permitir déficit” como un permiso, pero no lo es.
- Se normaliza pedir excepciones para operaciones que deberían ser válidas.
- La misma operación se comporta distinto en `executeSubstitution` (donde `allow_under_quota` sí bloquea la vacante) y en el editor manual.

### Recomendación

1. Decidir la semántica:
   - Si `allow_under_quota = false`: déficit es **duro** para cualquier operación que lo reduzca.
   - Si `allow_under_quota = true`: déficit es **permitido** sin override (o con un aviso informativo, no bloqueante).
2. Alinear `changeAssignment`, `executeSubstitution` y la UI.
3. Test con ambas configuraciones para remove, move, swap y add.

### Test que falta

- Matriz `{allow_under_quota: 0,1} × {remove, move, swap, add}`.
- Verificar que la UI no pide motivo cuando la configuración lo permite.

---

## R-10 · Agregar a un turno con déficit se trata como una excepción

**Severidad:** P0 · Crítico  
**Ubicación:** `lib/features/shifts/data/repositories/shift_repository_impl.dart:1228-1244` (`_checkCoverage`) y `shift_editor_sheet.dart:420-469` (la UI exige motivo para cualquier blanda).

### Síntoma

Si un turno tiene cupo 3 y 1 persona, agregar una segunda persona mejora la cobertura. Pero `_checkCoverage` evalúa el resultado (2 < 3) y añade una violación blanda `targetQuota` “queda con déficit”. El editor muestra “Requiere una excepción” y obliga a escribir un motivo para **mejorar** la cobertura.

### Evidencia

```text
ADD-TO-DEFICIT applied=false codes=[RuleViolationCode.targetQuota]
```

Reproducción: `probe_core_findings_test.dart` → “adding a person to a deficit shift demands an override”.

### Impacto

- Se desincentiva cubrir turnos deficitarios.
- El registro de cambios se llena de “excepciones” que no lo son.
- El administrador aprende a ignorar las advertencias.
- Un turno que sigue en déficit no debería ser una excepción: ya lo estaba antes.

### Recomendación

1. Comparar cobertura antes y después. Solo advertir si el cambio **empeora** la cobertura.
2. Para `add`, nunca exigir override por déficit; como mucho, informar del estado resultante.
3. Para `remove`/`move`/`swap`, evaluar la pérdida neta.
4. Test: add a turno 1/3 → `applied == true` sin override.

### Test que falta

- Add a turno 1/3, 2/3, 3/3, 4/3.
- Add a turno que ya está en déficit de activos.
- Remove que empeora vs. remove que no cambia la cobertura.

---

## Resumen de cambios mínimos para cerrar P0

| ID | Cambio mínimo | Test de regresión |
|---|---|---|
| R-01 | Acumular violaciones; no retornar en la primera. | Blanda antes de dura. |
| R-02 | No escribir `balance` en `updateNeighbor`. | Editar tras ledger. |
| R-03 | Validar cobertura resultante en sustitución. | Activo→apoyo con mínimo 2. |
| R-04 | Ruta de datos fuera de `.dart_tool`; tests aislados. | Suite con app abierta. |
| R-05 | Exigir mapa completo antes de auditar. | Auditoría parcial. |
| R-06 | Reversión/compensación de ledger. | Falta→presente. |
| R-07 | Ventana de auditoría por `ends_at`. | Auditar antes de terminar. |
| R-08 | Snapshot de plantilla en el turno. | Editar cupo histórico. |
| R-09 | Aplicar `allow_under_quota` de verdad. | Matriz 0/1. |
| R-10 | No marcar como excepción mejorar cobertura. | Add a 1/3. |
