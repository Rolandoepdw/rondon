# 05 — Gap Analysis and Execution Plan

Status reflects the code after the manual-planning iteration. Priorities: `P0`
this iteration, `P1` next, `P2` later.

## P0 — completed in this iteration

### GAP-001 — Cross-date assignment swap

- **Status:** `DONE`.
- **What landed:** `IShiftRepository.evaluateAssignmentChange` /
  `changeAssignment`; `AssignmentChangeType.swap`; `ShiftEditorCubit`;
  `ShiftEditorSheet`; “Intercambiar” action in Today and Calendar.
- **Rules:** hard same-day/duplicate/audited/substitute blocks; soft rest,
  gender, security, quota and under-quota warnings; override requires reason.
- **Tests:** `T-SWAP-01..06`, `T-UI-01`.

### GAP-002 — Add / move / remove assignments without penalty

- **Status:** `DONE`.
- **What landed:** `AssignmentChangeType.add/move/remove`; target picker;
  neighbor picker; neutral remove; no ledger movement.
- **Tests:** `T-EDIT-01..08`.

### GAP-003 — Soft-rule override with reason

- **Status:** `DONE`.
- **What landed:** `AssignmentChangeEvaluation` with hard/soft violations;
  reason required when override is needed; UI preview; apply disabled for hard
  violations.
- **Tests:** `T-OVR-01..03` (repository-level).

### GAP-004 — Change log

- **Status:** `DONE` for storage; `MISSING` for UI history.
- **What landed:** schema v4 `schedule_change_log`; repository writes for
  `ADD/REMOVE/MOVE/SWAP/REPLACE`; violations JSON + reason.
- **Tests:** `T-LOG-01..03`.

### GAP-005 — Deterministic seed scenarios

- **Status:** `DONE`.
- **What landed:** `SeedScenario` + `DatabaseSeeder.load` with `demoFull`,
  `edgeRest`, `edgeGender`, `edgeDeficit`, `edgeAudit`, `empty`; stable IDs;
  fixed anchor; Settings picker.
- **Tests:** `T-SEED-01..08`.

### GAP-006 — Test tools and fixtures

- **Status:** `DONE` (initial).
- **What landed:** `test/support/db_harness.dart`, `result.dart`,
  `shift_fixtures.dart`, `scenario_loader.dart`; widget test harness in
  `test/widget/shift_editor_flow_test.dart`.
- **Next:** migrate the remaining integration tests to the shared harness.

### GAP-007 — DST-safe calendar arithmetic

- **Status:** `DONE`.
- **Why:** adding `Duration(days: 1)` across a DST boundary can repeat the same
  calendar day; this caused the seed to generate duplicate `(date, template)`
  pairs on 2026-11-01 in a US timezone.
- **Fix:** use `DateTime(year, month, day ± n)` in the planner, generator window
  and seed; keep UTC date differences for comparisons.
- **Tests:** seed and schedule tests now pass with the fixed anchor.

## External review triage (2026-12-04)

The review in `rondon_doc/revisions/00..09` was done without this workbench. It
found real defects. The response is in `revisions/09_RESPUESTA_AGENTE.md`.

| Review ID | Status after this pass | Note |
| :--- | :--- | :--- |
| R-01 | FIXED | Same-day hard no longer hidden by soft rest. |
| R-02 | FIXED | `updateNeighbor` does not write balance. |
| R-03 | FIXED | Substitution validates resulting quota/active minimum. |
| R-04 | FIXED | Desktop DB in AppData; tests use temp path. |
| R-05 | FIXED | Full audit map required. |
| R-06 | FIXED | Compensating ledger entry on status reversal. |
| R-07 | FIXED | Audit after `ends_at`. |
| R-08 | DEFERRED | Template snapshot/versioning is a P1 model change. |
| R-09 | FIXED | `allow_under_quota` changes the decision. |
| R-10 | FIXED | Add to deficit does not require override. |
| R-11 | DEFERRED | Hourly interval overlap is a P1 model change. |
| R-12 | FIXED | No 45-day dashboard cutoff. |
| R-13 | FIXED | Seed derives status from coverage; invariant test added. |
| R-14 | FIXED | Gender is hard in all paths. |
| R-15/R-35 | FIXED | Past shifts cannot be replanned. |
| R-16 | FIXED | Substitute-of-substitute blocked. |
| R-17 | FIXED | `replacementShiftId` + request token. |
| R-18 | FIXED | `_safeEmit`/`isClosed`. |
| R-19 | FIXED | Request tokens for dashboard/range. |
| R-20 | FIXED | Audit starts pending and blocks save. |
| R-21 | DEFERRED | Reopen audit with compensation is P1. |
| R-25 | FIXED | Seed is one transaction. |
| R-26 | PARTIAL | v1→v2 fixed; v2→v3 consolidation still pending. |
| R-27 | FIXED | Ledger update trigger adjusts both neighbors. |
| R-28 | FIXED | UTC parse to local. |
| R-29 | FIXED | Inactive target blocked in swap. |
| R-31 | FIXED | Candidate errors propagate. |
| R-33 | FIXED | Settings checks `Either` and reloads. |
| R-34 | FIXED | Calendar selects first day on month change. |
| R-38 | FIXED | Stable ordering for shifts/templates/assignments. |
| R-39 | FIXED | New templates get next display order. |
| R-43 | PARTIAL | Credit chip and copys; remaining copy debt. |

## P1 — next iteration

### GAP-023 — Template snapshot / versioning (R-08)

- **Status:** `DEFERRED`.
- **Why:** Editing a template currently changes the interpretation of past
  shifts. A snapshot per shift or versioned templates is required.
- **Target:** decide between snapshot columns on `scheduled_shifts` and a
  `shift_template_versions` table; migrate and read history from the snapshot.

### GAP-024 — Hourly interval overlap (R-11)

- **Status:** `DEFERRED`.
- **Why:** The model compares dates, not `starts_at`/`ends_at`. With
  `minDays = 0`, 22:00–02:00 and 00:00–04:00 can overlap.
- **Target:** compute real intervals and forbid overlap regardless of day gap.

### GAP-025 — Audit reopen (R-21)

- **Status:** `DEFERRED`.
- **Target:** reopen with compensating entries, reason and change log; then
  re-audit.

### GAP-026 — Neighbor delete UX (R-22)

- **Status:** `DEFERRED`.
- **Target:** “Dar de baja” (deactivate) as the primary action; hard delete only
  when no history exists.

### GAP-027 — Notification/EN_CURSO dead feature (R-23)

- **Status:** `DEFERRED`.
- **Target:** implement scheduler/permissions or remove the promise.

### GAP-028 — Query batching (R-24)

- **Status:** `PARTIAL`.
- **Target:** batch shifts/assignments/templates and candidate queries; add
  performance threshold.

### GAP-029 — v2→v3 duplicate consolidation (R-26)

- **Status:** `PARTIAL`.
- **Target:** define merge policy for duplicate shifts and assignments.

### GAP-030 — Change log visibility (R-40)

- **Status:** `MISSING`.
- **Target:** read API + history UI.

### GAP-031 — Midnight reload and remaining UX (R-32/R-42/R-44/R-45)

- **Status:** `PARTIAL`.
- **Target:** clock/focus refresh, ledger error state, E.164, domain error copy.

### GAP-008 — Audit correction / reopen

- **Status:** `MISSING`.
- **Why:** a mistaken audit is irreversible without editing SQLite.
- **Target:** `WF-AUDIT-02`; compensating ledger entries; reset
  `balance_impacted`; reason + change log; re-audit.
- **Risk:** double-pay/double-penalty; needs tests first.

### GAP-009 — Change-log visibility

- **Status:** `MISSING`.
- **Why:** the log is stored but the operator cannot see why a shift changed.
- **Target:** compact history in the shift editor or a shift detail sheet;
  show action, reason, violations, timestamp.

### GAP-010 — Inactive neighbors still occupy coverage/rest

- **Status:** `PARTIAL`.
- **Why:** `ScheduledShiftEntity.effectiveAssignments` and `_coverageStatus`
  filter `FALTA` but not `neighbor.isActive`; deactivating someone after
  scheduling leaves them counting as cover and blocking rest.
- **Target:** either remove future assignments on deactivation (with warning) or
  exclude inactive neighbors from coverage and rest checks. Decide in `D-009`.

### GAP-011 — Template edits do not revalidate existing shifts

- **Status:** `PARTIAL`.
- **Why:** changing quota/min-active/gender after generation changes the
  displayed coverage but not the assignments.
- **Target:** warning + optional revalidation pass; never silently mutate audited
  shifts.

### GAP-012 — Audit notes are write-only

- **Status:** `MISSING`.
- **Why:** notes are stored but no page opens an audited shift.
- **Target:** read-only audit detail or history entry.

### GAP-013 — Future assignment preview in neighbor detail

- **Status:** `MISSING`.
- **Why:** the operator cannot see upcoming shifts when choosing a person.
- **Target:** “Próximas guardias” section.

### GAP-014 — Generation insert is not conflict-tolerant

- **Status:** `PARTIAL`.
- **Why:** a concurrent duplicate `(date, template)` rolls back the whole batch.
- **Target:** `ConflictAlgorithm.ignore` or per-shift conflict handling, plus a
  test.

## P2 — later

- `GAP-015` Export/import backup.
- `GAP-016` Notification tracking / scheduled reminders.
- `GAP-017` Vacation/unavailability date ranges.
- `GAP-018` Weekly load cap (`R-SOFT-06`).
- `GAP-019` Drag-and-drop calendar editing.
- `GAP-020` Change-log retention/export.
- `GAP-021` Destructive rebuild of a range (`WF-PLAN-09`).
- `GAP-022` Clear-data semantics for `app_settings` (currently preserved).

## Existing risks

| ID | Risk | Status |
| :--- | :--- | :--- |
| `RISK-01` | Swapping substitutes can leave a dangling `substitute_for_neighbor_id`. | Blocked by `R-HARD-08`. |
| `RISK-02` | A swap can create a same-day conflict. | Hard check. |
| `RISK-03` | A swap can silently break future rest. | Bidirectional check. |
| `RISK-04` | Overriding under-quota can hide a safety problem. | Visible warning + log. |
| `RISK-05` | Manual changes must not alter ledger. | Repository only writes change log. |
| `RISK-06` | Audit reopen can double-pay if compensating entries are wrong. | P1 tests before implementation. |
| `RISK-07` | DST can repeat a calendar day. | Fixed; keep calendar arithmetic. |
| `RISK-08` | Inactive neighbors still count as coverage. | `GAP-010`. |
| `RISK-09` | Template edits change displayed coverage without revalidation. | `GAP-011`. |

## Definition of done for this iteration

- [x] `WF-PLAN-04..07` reachable from the UI.
- [x] Soft override requires a reason and writes a change-log row.
- [x] Hard violations are impossible to apply.
- [x] Deterministic `demoFull` seed covers all documented cases.
- [x] Shared test helpers exist; new tests pass.
- [x] `flutter analyze` clean.
- [x] Full test suite green (55 tests).
- [x] Windows build/run verified after the final commit.
