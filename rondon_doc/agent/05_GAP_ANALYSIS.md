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

## P1 — next iteration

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
- [x] Full test suite green (39 tests).
- [x] Windows build/run verified after the final commit.
