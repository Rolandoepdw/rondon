# 05 â€” Gap Analysis and Execution Plan

Status reflects the code after the manual-planning iteration. Priorities: `P0`
this iteration, `P1` next, `P2` later.

## P0 â€” completed in this iteration

### GAP-001 â€” Cross-date assignment swap

- **Status:** `DONE`.
- **What landed:** `IShiftRepository.evaluateAssignmentChange` /
  `changeAssignment`; `AssignmentChangeType.swap`; `ShiftEditorCubit`;
  `ShiftEditorSheet`; â€œIntercambiarâ€ action in Today and Calendar.
- **Rules:** hard same-day/duplicate/audited/substitute blocks; soft rest,
  gender, security, quota and under-quota warnings; override requires reason.
- **Tests:** `T-SWAP-01..06`, `T-UI-01`.

### GAP-002 â€” Add / move / remove assignments without penalty

- **Status:** `DONE`.
- **What landed:** `AssignmentChangeType.add/move/remove`; target picker;
  neighbor picker; neutral remove; no ledger movement.
- **Tests:** `T-EDIT-01..08`.

### GAP-003 â€” Soft-rule override with reason

- **Status:** `DONE`.
- **What landed:** `AssignmentChangeEvaluation` with hard/soft violations;
  reason required when override is needed; UI preview; apply disabled for hard
  violations.
- **Tests:** `T-OVR-01..03` (repository-level).

### GAP-004 â€” Change log

- **Status:** `DONE` for storage; `MISSING` for UI history.
- **What landed:** schema v4 `schedule_change_log`; repository writes for
  `ADD/REMOVE/MOVE/SWAP/REPLACE`; violations JSON + reason.
- **Tests:** `T-LOG-01..03`.

### GAP-005 â€” Deterministic seed scenarios

- **Status:** `DONE`.
- **What landed:** `SeedScenario` + `DatabaseSeeder.load` with `demoFull`,
  `edgeRest`, `edgeGender`, `edgeDeficit`, `edgeAudit`, `empty`; stable IDs;
  fixed anchor; Settings picker.
- **Tests:** `T-SEED-01..08`.

### GAP-006 â€” Test tools and fixtures

- **Status:** `DONE` (initial).
- **What landed:** `test/support/db_harness.dart`, `result.dart`,
  `shift_fixtures.dart`, `scenario_loader.dart`; widget test harness in
  `test/widget/shift_editor_flow_test.dart`.
- **Next:** migrate the remaining integration tests to the shared harness.

### GAP-007 â€” DST-safe calendar arithmetic

- **Status:** `DONE`.
- **Why:** adding `Duration(days: 1)` across a DST boundary can repeat the same
  calendar day; this caused the seed to generate duplicate `(date, template)`
  pairs on 2026-11-01 in a US timezone.
- **Fix:** use `DateTime(year, month, day Â± n)` in the planner, generator window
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
| R-08 | FIXED | Template snapshot columns on `scheduled_shifts` (v6). |
| R-09 | FIXED | `allow_under_quota` changes the decision. |
| R-10 | FIXED | Add to deficit does not require override. |
| R-11 | RESOLVED | `minDays >= 1`; no zero-gap overlap is possible. |
| R-12 | FIXED | No 45-day dashboard cutoff. |
| R-13 | FIXED | Seed derives status from coverage; invariant test added. |
| R-14 | FIXED | Gender is hard in all paths. |
| R-15/R-35 | FIXED | Past shifts cannot be replanned. |
| R-16 | FIXED | Substitute-of-substitute blocked. |
| R-17 | FIXED | `replacementShiftId` + request token. |
| R-18 | FIXED | `_safeEmit`/`isClosed`. |
| R-19 | FIXED | Request tokens for dashboard/range. |
| R-20 | FIXED | Audit starts pending and blocks save. |
| R-21 | FIXED | Reopen with compensations, reason, reset and change log. |
| R-25 | FIXED | Seed is one transaction. |
| R-26 | PARTIAL | v1â†’v2 fixed; v2â†’v3 consolidation still pending. |
| R-27 | FIXED | Ledger update trigger adjusts both neighbors. |
| R-28 | FIXED | UTC parse to local. |
| R-29 | FIXED | Inactive target blocked in swap. |
| R-31 | FIXED | Candidate errors propagate. |
| R-33 | FIXED | Settings checks `Either` and reloads. |
| R-34 | FIXED | Calendar selects first day on month change. |
| R-38 | FIXED | Stable ordering for shifts/templates/assignments. |
| R-39 | FIXED | New templates get next display order. |
| R-43 | PARTIAL | Credit chip and copys; remaining copy debt. |

## P1 â€” next iteration

### GAP-023 â€” Template snapshot / versioning (R-08)

- **Status:** `DONE`.
- **What landed:** schema v6 adds `template_name`, `start_time`, `end_time`,
  `target_quota`, `min_active_profiles` and `allowed_gender` to
  `scheduled_shifts`; generation and the seeder write them; reads use the
  snapshot with a legacy fallback.
- **Tests:** `v6_product_decisions_integration_test.dart`.

### GAP-024 â€” Hourly interval overlap (R-11)

- **Status:** `RESOLVED`.
- **Why:** `minDays = 0` is forbidden by the repository and the UI; the planner
  never gives one person two shifts on the same date.
- **Consequence:** no hourly interval model is required for this product.

### GAP-025 â€” Audit reopen (R-21)

- **Status:** `DONE`.
- **What landed:** `reopenShiftAudit` inserts compensating
  `AJUSTE_MANUAL_ADMIN` rows, resets assignments to pending, restores coverage
  status and writes `REOPEN_AUDIT` with the reason. UI: â€œReabrir auditorÃ­aâ€.
- **Tests:** reversal, reason required, re-audit.

### GAP-026 â€” Neighbor delete UX (R-22)

- **Status:** `DONE`.
- **What landed:** detail page primary action is â€œDar de bajaâ€
  (`setNeighborActive`), with reactivation. Hard delete is not exposed.

### GAP-030 â€” Change log visibility (R-40)

- **Status:** `DONE`.
- **What landed:** `getChangeLog` with joins and filters by shift/neighbor/action/
  date/text; `ChangeLogPage`; entry points in Settings and the shift editor.
- **Tests:** filter coverage in `v6_product_decisions_integration_test.dart`.

### GAP-032 â€” Calendar exceptions

- **Status:** `DONE` (first slice).
- **What landed:** `schedule_exceptions` table; repository; planner exclusion;
  Settings â†’ â€œNoches sin rondaâ€.
- **Tests:** generation skips the excluded date.

### GAP-027 - Notification/EN_CURSO dead feature (R-23)

- **Status:** `DONE`.
- **What landed:** real local scheduler and derived `EN_CURSO` (`D-030`, `D-031`). Push/remote notifications remain out of scope.

### GAP-028 â€” Query batching (R-24)

- **Status:** `DONE`.
- **What landed:** batched shift/assignment/template hydration; pending-audit
  end boundary is evaluated in SQL with a dedicated total query; the "Ver
  todas" sheet pages 100 rows at a time.
- **Tests:** 2,200-shift pending-query test (`pending_audits_query_test.dart`).

### GAP-029 â€” v2â†’v3 duplicate consolidation (R-26)

- **Status:** `DONE`.
- **What landed:** v2 consolidation preserves the same-neighbor decision,
  aborts on conflicting decisions, recalculates coverage when pending rows
  remain, and never leaves an `AUDITADO + PENDIENTE` shift.
- **Tests:** four v2 migration cases including rollback on conflict.

### GAP-031 â€” Midnight reload and remaining UX (R-32/R-42/R-44/R-45)

- **Status:** `PARTIAL`.
- **Target:** clock/focus refresh, ledger error state, E.164, domain error copy.

### GAP-008 â€” Audit correction / reopen

- **Status:** `DONE`.
- **What landed:** `reopenShiftAudit`; compensating ledger rows; reset
  `balance_impacted`; reason + `REOPEN_AUDIT` log; re-audit allowed.
- **Tests:** double reversal and re-audit in the v6 integration suite.

### GAP-009 â€” Change-log visibility

- **Status:** `DONE`.
- **What landed:** filtered `ChangeLogPage` and `getChangeLog`; action, reason,
  violations and timestamp are visible.

### GAP-010 - Inactive neighbors still occupy coverage/rest

- **Status:** `DONE`.
- **What landed:** deactivation removes future pending assignments in the same transaction, recalculates coverage and logs each `REMOVE`. Past/audited history and ledger stay untouched.

### GAP-011 â€” Template edits do not revalidate existing shifts

- **Status:** `DONE`.
- **Why:** existing shifts now keep their template snapshot, so editing a
  template no longer changes the displayed coverage or rules of past/future
  generated shifts. Only subsequently generated shifts use the new values.

### GAP-012 â€” Audit notes are write-only

- **Status:** `MISSING`.
- **Why:** notes are stored but no page opens an audited shift.
- **Target:** read-only audit detail or history entry.

### GAP-013 â€” Future assignment preview in neighbor detail

- **Status:** `MISSING`.
- **Why:** the operator cannot see upcoming shifts when choosing a person.
- **Target:** â€œPrÃ³ximas guardiasâ€ section.

### GAP-014 â€” Generation insert is not conflict-tolerant

- **Status:** `PARTIAL`.
- **Why:** a concurrent duplicate `(date, template)` rolls back the whole batch.
- **Target:** `ConflictAlgorithm.ignore` or per-shift conflict handling, plus a
  test.

## P2 â€” later

- `GAP-015` Export/import backup â€” **DONE** (JSON backup/restore).
- `GAP-016` Notification tracking / scheduled reminders - **DONE**.
- `GAP-017` Vacation/unavailability date ranges â€” partially covered by calendar
  exceptions.
- `GAP-018` Weekly load cap (`R-SOFT-06`).
- `GAP-019` Drag-and-drop calendar editing.
- `GAP-020` Change-log retention/export.
- `GAP-021` Destructive rebuild of a range (`WF-PLAN-09`).
- `GAP-022` Clear-data semantics for `app_settings` (currently preserved).
- `GAP-033` Google Drive backup - **DONE** behind build-time OAuth config; no sync.
- `GAP-034` Change log survives shift deletion - **DONE** (v7 snapshots).

## Existing risks

| ID | Risk | Status |
| :--- | :--- | :--- |
| `RISK-01` | Swapping substitutes can leave a dangling `substitute_for_neighbor_id`. | Blocked by `R-HARD-08`. |
| `RISK-02` | A swap can create a same-day conflict. | Hard check. |
| `RISK-03` | A swap can silently break future rest. | Bidirectional check. |
| `RISK-04` | Overriding under-quota can hide a safety problem. | Visible warning + log. |
| `RISK-05` | Manual changes must not alter ledger. | Repository only writes change log. |
| `RISK-06` | Audit reopen can double-pay if compensating entries are wrong. | Tested; entries reverse the net ledger sum. |
| `RISK-07` | DST can repeat a calendar day. | Fixed; keep calendar arithmetic. |
| `RISK-08` | Inactive neighbors still count as coverage. | Resolved by deactivation cleanup (`GAP-010`). |
| `RISK-09` | Template edits change displayed coverage without revalidation. | Resolved by snapshots (`GAP-011`). |
| `RISK-10` | A hard delete could destroy accounting history. | Blocked for audited shifts and any shift with ledger rows. |

## Definition of done for this iteration

- [x] `WF-PLAN-04..07` reachable from the UI.
- [x] Soft override requires a reason and writes a change-log row.
- [x] Hard violations are impossible to apply.
- [x] Deterministic `demoFull` seed covers all documented cases.
- [x] Shared test helpers exist; new tests pass.
- [x] Template snapshots, audit reopen, full change log, exceptions, backup,
  shift delete and neighbor deactivation landed.
- [x] `flutter analyze` clean.
- [x] Full test suite green (91 tests).
- [x] Windows build/run verified after the final commit.

## Second audit remediation (2026-12-06)

| ID | Status | Fix |
| :--- | :--- | :--- |
| S-01 | FIXED | Planning locked at `startsAt`; exceptions future-only; delete/deactivation guarded. |
| S-02 | FIXED | Nullable `shift_id` + `shift_snapshot_id`; history reads after deletion. |
| S-03 | FIXED | Batched shift hydration + `getPendingAudits(limit, offset)`; reschedule after `runApp`. |
| S-04 | FIXED | `ensureSettingsDefaults` on restore and insert-on-missing toggles. |
| S-05 | FIXED | Seven morning reminders in the window. |
| S-06 | FIXED | `refreshAll()` after deactivation, exceptions, restore and seed. |
| S-07 | FIXED | Paginated change log with total. |
| S-08 | FIXED | `display_order` snapshot (v9). |
| S-09 | FIXED | v2→v3 consolidates assignments/ledger. |
| S-10 | FIXED | Path resolver accepts a temporary base; test is hermetic. |
| S-11 | FIXED | Normalized unique exception index and global/specific validation. |
| S-12 | FIXED | Pre-restore backup. |
| S-13/S-14 | FIXED | Delete/deactivation block decided or audited legacy attendance. |
| S-15 | FIXED | Generation concurrency guard. |
| S-16 | FIXED | Calendar range refresh. |
| S-17 | FIXED | Snapshot-id filter. |
| S-18 | PARTIAL | v2 fixture added; v1/v3/v4/v6/v7 fixtures still pending. |
| S-19/S-20/S-21 | FIXED | Test comment, exception copy, E.164 normalization. |
| S-22 | PARTIAL | Neighbor-name log removed; raw SQLite domain mapping pending. |

## Third audit remediation (2026-12-12)

| ID | Status | Fix |
| :--- | :--- | :--- |
| T-01 | FIXED | v2 duplicate consolidation reconciles decisions, ledger and coverage; conflicting decisions abort with rollback. |
| T-02 | FIXED | Evening reminders skip audited and ended shifts using `endsAt` at the reminder instant. |
| T-03 | FIXED | “Ver todas” paginates 100 at a time with explicit range and “Cargar más”. |
| T-04 | FIXED | Pending-audit end boundary moved to SQL count/page queries; 2,200-shift test. |
| T-05 | FIXED | Shared future-date validation in `addException`, preview and cleanup. |
| T-06 | FIXED | v9 migration keeps global exception, removes overlapping template-specific rows and rebuilds unique index. |
| T-07 | FIXED | Backup metadata uses real `PRAGMA user_version`; newer schema rejected; v8 restore covered. |
| Extra | FIXED | Backup filenames claimed exclusively to prevent same-instant overwrite. |

## Fourth audit remediation (2026-12-16)

| ID | Status | Fix |
| :--- | :--- | :--- |
| T4-01 | FIXED | Shared idempotent ledger-trigger/index helpers run after upgrades and balance is reconciled from ledger; migrated v2 has same triggers/indexes as fresh v9. |
| T4-02 | FIXED | Restore normalizes legacy exceptions with the shared pure rule before insertion (dedup exact scopes, global wins over template-specific). |
| T4-03 | FIXED | v2 decision transfer copies substitute flag/root and effective profile; reopen + re-audit keeps substitute reward and profile. |
| T4-04 | FIXED | Colliding ledger nets reconcile to one attendance impact per neighbor; net-zero correction pairs are preserved; unresolvable conflicts abort. |
| T4-05 | FIXED | `pendingSheetShifts` isolates the sheet list and `_pendingRequest` discards stale pending loads; dashboard refresh no longer skips rows. |
| T4-06 | FIXED | `MigrationConflictException` gives a clean message; startup recovery screen preserves a raw DB copy and retries. |

**Fourth audit test rows:** `T-T4-01..06` in `06_TEST_MATRIX.md`; suite grows to **111 tests**
(also completed the v5 migration fixture with the missing real tables/columns).