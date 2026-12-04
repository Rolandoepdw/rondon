# 02 — Workflow Catalogue

Each workflow is a contract. When code changes, update the status and the
pointers. Status values: `DONE`, `PARTIAL`, `MISSING`, `DEFERRED`.

## 1. Setup workflows

### WF-SETUP-01 — Register or edit a neighbor

- **Trigger:** Community → Vecinos → “Agregar vecino” or tap a neighbor → edit.
- **Preconditions:** none.
- **Steps:** name required; optional phone/notes; gender; operational profile;
  active flag; optional base squad.
- **Postconditions:** neighbor persisted; directory refreshed; inactive neighbors
  remain visible and can be reactivated.
- **Rules:** `R-HARD-04` (inactive cannot be scheduled), `R-HARD-07` (form
  validation).
- **Failure modes:** duplicate name is allowed (suffix not enforced); delete is
  blocked if ledger/assignments exist.
- **Current status:** `DONE`.
- **Pointers:** `lib/features/neighbors/presentation/pages/neighbor_form_page.dart`,
  `lib/features/neighbors/data/repositories/neighbor_repository_impl.dart`.

### WF-SETUP-02 — Create or edit a squad

- **Trigger:** Community → Cuadrillas → create/edit.
- **Preconditions:** at least one neighbor.
- **Steps:** name; optional preferred template; select members.
- **Postconditions:** membership is persisted; members removed from the squad are
  released to general rotation; members added are linked.
- **Rules:** a neighbor belongs to at most one base squad.
- **Current status:** `DONE`.
- **Pointers:** `lib/features/neighbors/presentation/pages/base_squad_form_page.dart`,
  `lib/features/neighbors/data/repositories/base_squad_repository_impl.dart`.

### WF-SETUP-03 — Create, deactivate or reactivate a template

- **Trigger:** Community → Plantillas.
- **Preconditions:** none.
- **Steps:** name; start/end `HH:mm`; target quota ≥ 1; min active 0..quota;
  gender policy; active flag.
- **Postconditions:** template is visible to the operator even when inactive;
  only active templates are used by the planner; existing generated shifts keep
  their template.
- **Current status:** `DONE`.
- **Pointers:** `lib/features/shifts/presentation/pages/shift_template_form_page.dart`,
  `lib/features/settings/presentation/pages/shift_templates_page.dart`.

### WF-SETUP-04 — Configure rules

- **Trigger:** Ajustes.
- **Steps:** minimum rest days (0..30); allow under-quota; morning/evening
  reminder times.
- **Postconditions:** settings persist in `app_settings`.
- **Current status:** `DONE`.
- **Note:** reminder times are stored but do not schedule automatic alarms.

## 2. Planning workflows

### WF-PLAN-01 — Generate a base plan

- **Trigger:** “Planificar” on Today or Calendar; date range picker.
- **Preconditions:** ≥ 1 active template; ≥ 1 active neighbor.
- **Steps:**
  1. Load active templates, squads, active neighbors, rest setting and existing
     shifts around the requested range.
  2. For each date/template not already present: pick a squad, fill vacancies,
     enforce active minimum, cap at quota.
  3. Persist shifts + assignments in one transaction.
- **Postconditions:** new shifts in `PLANIFICADO` or `DEFICIT_OPERATIVO`;
  existing shifts untouched.
- **Rules:** `R-HARD-01..08`, `R-SOFT-01..05`.
- **Current status:** `DONE`.
- **Pointers:** `lib/features/shifts/domain/services/schedule_planner.dart`,
  `lib/features/shifts/domain/usecases/generate_cycle_schedule.dart`.

### WF-PLAN-02 — Regenerate over an existing range

- **Trigger:** same as WF-PLAN-01 with overlapping dates.
- **Contract:** fill only missing `(date, template)` pairs. Never duplicate,
  overwrite or delete an existing shift; manual changes survive.
- **Current status:** `DONE` (fill-missing only).
- **Deferred:** destructive rebuild mode (`WF-PLAN-09`).

### WF-PLAN-03 — Replace an absent neighbor

- **Trigger:** tap a member chip → replacement sheet; or a deficit needs cover.
- **Preconditions:** shift not audited; original assignment not already absent;
  shift is today or future; original is not a substitute.
- **Steps:** list eligible candidates (active, gender-compatible, rest, not
  already assigned); choose candidate or leave vacant.
- **Ledger:** original receives `-1` immediately; substitute receives `+1` only
  at audit.
- **Postconditions:** original `FALTA/balance_impacted=1`; substitute
  `PENDIENTE`; shift `REPLANIFICADO` or `DEFICIT_OPERATIVO`. If
  `allow_under_quota = 0`, the resulting shift must still meet quota and active
  minimum.
- **Failure modes:** under-quota disabled; substitute inside rest window; inactive;
  wrong gender; already assigned; audited shift; past shift; substitute of a
  substitute.
- **Current status:** `DONE`.
- **Pointers:** `lib/features/shifts/presentation/widgets/replacement_bottom_sheet.dart`,
  `ShiftRepositoryImpl.executeSubstitution`.

### WF-PLAN-04 — Swap two titular assignments across dates (**key workflow**)

- **Example:** shift A on day 15 has neighbor X; shift B on day 18 has neighbor Y.
  X cannot work on 15, Y can. Operator swaps: Y goes to 15, X goes to 18.
- **Trigger (target):** shift card → “Ajustar” → assignment → “Intercambiar”.
- **Preconditions:** both shifts exist, are today/future, and are not audited;
  both assignments are titulares (not substitutes); both neighbors active.
- **Steps:**
  1. Operator selects source assignment and target assignment.
  2. App evaluates: hard duplicates, same-day conflict, rest for both after the
     swap, gender policy of both templates, resulting quota/security.
  3. App shows warnings. If only soft violations, operator must confirm with a
     reason; if hard violations, operation is blocked.
  4. App applies the swap atomically and records a change-log entry.
- **Postconditions:** X belongs to B, Y belongs to A; neither shift exceeds
  quota by accident; statuses recalculated; no ledger change.
- **Failure modes:** no target shifts; target assignment is a substitute; audited
  shift; hard same-day conflict.
- **Current status:** `DONE`.
- **Pointers:** `ShiftRepositoryImpl.changeAssignment`, `ShiftEditorSheet`,
  `ShiftEditorCubit`.

### WF-PLAN-05 — Move an assignment to an empty slot

- **Trigger (target):** adjust shift → assignment → “Mover”.
- **Preconditions:** target shift exists, not audited, same or different date.
- **Steps:** select target shift with vacancy; evaluate rest/gender/security/quota
  for the moving neighbor; override soft rules with reason if needed; apply.
- **Ledger:** none.
- **Current status:** `DONE` (`AssignmentChangeType.move` + target picker).

### WF-PLAN-06 — Add an unassigned neighbor to a shift

- **Trigger (target):** adjust shift → “Asignar alguien”.
- **Preconditions:** neighbor active, not already in the shift.
- **Steps:** search/list active neighbors; show eligibility warnings; override
  soft rules with reason; apply.
- **Ledger:** none.
- **Current status:** `DONE` (`AssignmentChangeType.add` + neighbor picker).

### WF-PLAN-07 — Remove an assignment

- **Trigger (target):** adjust shift → assignment → “Quitar”.
- **Preconditions:** shift not audited.
- **Steps:** confirm; if shift becomes under quota/security, show warning and
  require override/reason when configured.
- **Ledger:** none until audit; if the person actually missed, use WF-PLAN-03.
- **Current status:** `DONE` (neutral remove; absence path remains separate).

### WF-PLAN-08 — Override a soft rule

- **Trigger:** any manual planning operation that produces soft violations.
- **Contract:** show all violations; require a reason; apply atomically; log the
  override. Hard violations cannot be overridden.
- **Current status:** `DONE` (`AssignmentChangeEvaluation` + reason +
  `schedule_change_log`).
- **See:** `03_RULES_AND_OVERRIDES.md`.

### WF-PLAN-09 — Destructive rebuild of a range

- **Trigger:** future “Regenerar desde cero”.
- **Contract:** explicit confirmation + typed range; deletes/replaces existing
  un-audited shifts, preserves audited history and ledger.
- **Current status:** `DEFERRED`.

## 3. Audit workflows

### WF-AUDIT-01 — Audit a shift

- **Trigger:** Today/Calendar → Auditar.
- **Preconditions:** shift has ended (`ends_at`, including midnight crossing);
  not already audited; every assignment has an explicit present/falta decision.
- **Steps:** mark Present/Falta per person; notes; confirm.
- **Ledger:** absence → `-1` once; substitute presence → `+1` once; titular
  presence → no change; reversing a penalized absence → compensating `+1`.
- **Postconditions:** shift `AUDITADO`; `balance_impacted=1` per audited person;
  repeated audit is a no-op.
- **Current status:** `DONE`.
- **Pointers:** `AuditShiftPage`, `ShiftRepositoryImpl.auditShiftAttendance`.

### WF-AUDIT-02 — Correct or reopen an audit

- **Trigger:** future “Reabrir auditoría” from an audited shift.
- **Contract:** do not edit or delete ledger rows. Insert compensating
  `AJUSTE_MANUAL_ADMIN` entries, reset `balance_impacted`, set shift back to
  `REPLANIFICADO`, and require a reason. Record a change-log entry.
- **Current status:** `MISSING`.
- **Priority:** P1.

## 4. Communication workflows

### WF-COMM-01 — Send a WhatsApp reminder

- **Trigger:** shift card → WhatsApp.
- **Steps:** choose group summary or individual; app opens WhatsApp with text.
- **Postconditions:** no state change; notification is not tracked.
- **Current status:** `DONE`.
- **Pointers:** `BuildReminderMessage`, `WhatsAppService`.

### WF-COMM-02 — Scheduled reminder engine

- **Contract:** automatic local reminders at configured times.
- **Current status:** `DEFERRED` (times stored only).

## 5. Data workflows

### WF-DATA-01 — Load a demo scenario

- **Trigger:** Ajustes → Datos locales → Cargar escenario.
- **Contract:** deterministic scenario with fixed IDs/names/genders/balances;
  covers normal, deficit, audit, gender, rest and substitution cases.
- **Current status:** `DONE` (scenarios `demoFull`, `edgeRest`, `edgeGender`,
  `edgeDeficit`, `edgeAudit`, `empty`).
- **Target:** `07_SEED_SCENARIOS.md`.

### WF-DATA-02 — Clear all data

- **Trigger:** Ajustes → Vaciar base.
- **Contract:** deletes ledger, assignments, shifts, neighbors, squads,
  templates; keeps settings. Requires confirmation.
- **Current status:** `DONE`.

### WF-DATA-03 — Export/import backup

- **Contract:** export a portable JSON/SQLite snapshot; import with validation.
- **Current status:** `DEFERRED`.

## 6. Review workflows

### WF-REVIEW-01 — Inspect a neighbor's ledger

- **Trigger:** neighbor detail.
- **Contract:** show every ledger movement with reason, date and signed delta.
- **Current status:** `DONE`.

### WF-REVIEW-02 — Inspect planning change history

- **Trigger:** future shift/assignment change log.
- **Contract:** show action, source/target, reason, violations, timestamp.
- **Current status:** `MISSING`.

## 7. Testing workflows

### WF-TEST-01 — Run the suite

```bash
flutter analyze
flutter test
```

- Integration tests share one SQLite file; `dart_test.yaml` fixes `concurrency: 1`.

### WF-TEST-02 — Load a scenario for manual QA

- **Target:** Ajustes or a debug-only command loads `SeedScenario.demoFull`,
  `edgeRest`, `edgeGender`, `edgeDeficit`, `edgeAudit`, `empty`.

## Workflow coverage checklist

- [x] Setup: neighbors, squads, templates, settings.
- [x] Generation and idempotent regeneration.
- [x] Absence replacement with ledger.
- [x] Cross-date swap.
- [x] Move assignment.
- [x] Add unassigned neighbor.
- [x] Remove assignment without penalty.
- [x] Soft-rule override with reason and log.
- [ ] Audit correction/reopen.
- [x] Deterministic scenario seed.
- [x] UI flow test for the editor entry point.
