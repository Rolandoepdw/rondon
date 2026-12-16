# 06 â€” Test Matrix and Tooling

## Commands

```bash
flutter analyze
flutter test
flutter test --no-pub test/integration/schedule_invariants_integration_test.dart
```

`dart_test.yaml` sets `concurrency: 1` because integration tests share the local
SQLite file.

## Implemented in the manual-planning iteration

| Test ID | File | Covers |
| :--- | :--- | :--- |
| `T-SWAP-01..06` | `test/integration/assignment_change_integration_test.dart` | clean swap, rest override, same-day hard block, audited block, inactive, move, remove, substitute block |
| `T-EDIT-01..08` | `test/integration/assignment_change_integration_test.dart` | add, move, remove, full target, inactive |
| `T-LOG-01..03` | `test/integration/assignment_change_integration_test.dart` | change-log row, reason, violations, no ledger movement |
| `T-SEED-02..08` | `test/integration/database_seeder_integration_test.dart` | deterministic `demoFull`, edge scenarios, empty reset |
| `T-UI-01` | `test/widget/shift_editor_flow_test.dart` | editor opens, actions visible, swap picker reachable, no overflow |
| `T-SUPPORT-01` | `test/support/*` | DB harness with temp path, fixtures, result helpers, scenario loader |
| `T-AUD-02` | `test/integration/audit_regression_integration_test.dart` | partial audit, early audit, absenceâ†’present compensation |
| `T-LEDGER-02` | `test/integration/ledger_regression_integration_test.dart` | edit without balance overwrite, ledger update trigger |
| `T-STATE-01` | `test/features/shifts/presentation/shifts_state_test.dart` | `replacementShiftId` + clearing candidates |
| `T-DB-02` | `test/database/app_database_path_test.dart` | desktop DB path is outside `.dart_tool` |
| `T-SEED-09` | `test/integration/database_seeder_integration_test.dart` | seed status matches derived coverage |
| `T-V6-01` | `test/integration/v6_product_decisions_integration_test.dart` | template snapshot survives template edit |
| `T-V6-02` | `test/integration/v6_product_decisions_integration_test.dart` | audit reopen reverses ledger, resets flags, logs and re-audits |
| `T-V6-03` | `test/integration/v6_product_decisions_integration_test.dart` | reopen requires reason and audited status |
| `T-V6-04` | `test/integration/v6_product_decisions_integration_test.dart` | shift delete blocked by audit/ledger, allowed otherwise |
| `T-V6-05` | `test/integration/v6_product_decisions_integration_test.dart` | change log filters by shift/neighbor/action/date/text |
| `T-V6-06` | `test/integration/v6_product_decisions_integration_test.dart` | calendar exception keeps the planner out of that night |
| `T-V6-07` | `test/integration/v6_product_decisions_integration_test.dart` | JSON backup restores everything and is idempotent |
| `T-V6-08` | `test/database/v6_migration_test.dart` | v5 data migrates to v6 snapshots/exceptions and rest normalizes |
| `T-V6-09` | `test/widget/product_pages_test.dart` | change log page renders entries and filters |
| `T-V6-10` | `test/widget/product_pages_test.dart` | exceptions page empty state and add dialog |
| `T-V7-01` | `test/integration/v7_integrity_integration_test.dart` | shift deletion keeps change-log snapshots |
| `T-V7-02` | `test/integration/v7_integrity_integration_test.dart` | guided deactivation removes future pending assignments and logs |
| `T-V7-03` | `test/integration/v7_integrity_integration_test.dart` | exception cleanup deletes safe shifts and blocks audited |
| `T-NOTIF-01` | `test/features/notifications/reminder_schedule_test.dart` | schedule ordering, skips, disabled reminders and stable IDs |
| `T-NOTIF-02` | `test/integration/reminder_coordinator_integration_test.dart` | coordinator schedules pending audits and tonight, clears when disabled |
| `T-BACKUP-02` | `test/integration/v6_product_decisions_integration_test.dart` | export to a chosen file and import back |
| `T-DRIVE-01` | `test/core/services/google_drive_service_test.dart` | Drive degrades safely when OAuth is not configured |
| `T-SEC-01` | `test/integration/temporal_boundary_integration_test.dart` | ended/in-progress shifts cannot be replanned, deleted or deactivated |
| `T-SEC-02` | `test/database/v2_migration_test.dart` | v2 duplicates consolidate assignments and ledger |
| `T-SEC-03` | `test/integration/v6_product_decisions_integration_test.dart` | old backup without notification keys gets defaults |
| `T-SEC-04` | `test/integration/v7_integrity_integration_test.dart` | history pagination, deleted-shift history and display order |
| `T-SEC-05` | `test/core/services/whatsapp_service_test.dart` | E.164 phone normalization |
| `T-T3-01` | `test/database/v2_migration_test.dart` | v2 duplicates reconcile decisions/ledger/coverage; conflict rolls back |
| `T-T3-02` | `test/features/notifications/reminder_schedule_test.dart`, `test/integration/reminder_coordinator_integration_test.dart` | evening reminders skip ended/audited shifts; reschedule removes them |
| `T-T3-03` | `test/widget/pending_audits_sheet_test.dart` | “Ver todas” pages 100+100+60 and reaches the oldest shift |
| `T-T3-04` | `test/integration/pending_audits_query_test.dart` | SQL end boundary, total/page and 2,200-shift performance |
| `T-T3-05` | `test/integration/temporal_boundary_integration_test.dart` | `addException`/cleanup reject today and past without data |
| `T-T3-06` | `test/database/v9_migration_test.dart` | v8 overlapping global/template exceptions deduplicate in v9 |
| `T-T3-07` | `test/integration/v6_product_decisions_integration_test.dart` | backup schema metadata is 9, v8 restores, newer rejected, filenames collide-proof |
| `T-T4-01` | `test/database/v2_migration_test.dart` | migrated v2 gains all triggers/indexes; audit and reopen move balance (`-1` → `0`) |
| `T-T4-02` | `test/integration/backup_restore_normalization_test.dart` | v8 restore deduplicates exact exceptions and keeps global over template-specific |
| `T-T4-03` | `test/database/v2_migration_test.dart` | v2 same-neighbor transfer preserves substitute flag/root/profile and reward after reopen |
| `T-T4-04` | `test/database/v2_migration_test.dart` | duplicate PRESENTE/FALTA ledgers keep one impact; net-zero correction pair preserved |
| `T-T4-05` | `test/integration/pending_audits_race_test.dart` | dashboard refresh during load-more keeps 120/120 pending rows without gaps |
| `T-T4-06` | `test/database/v2_migration_test.dart`, `test/widget/migration_recovery_page_test.dart` | clean conflict exception, raw copy recovery and recovery-screen copy/retry |

Current suite: **111 tests**, `flutter analyze` clean.

## Test layers

| Layer | What it proves | Location |
| :--- | :--- | :--- |
| Pure rules | Planning/rest/gender/coverage decisions without DB. | `test/features/shifts/domain/` |
| Use cases | Repository orchestration contracts. | `test/features/shifts/domain/usecases/` |
| Repositories + SQLite | Transactions, triggers, constraints, migrations. | `test/integration/` |
| UI | Actions are reachable and produce no exceptions/overflow. | `test/widget/` (target) |

## Existing tests

| Test ID | File | Covers |
| :--- | :--- | :--- |
| `T-PLAN-01` | `test/features/shifts/domain/usecases/generate_cycle_schedule_test.dart` | generation, rest, fair-share, security, same-day, squad rotation |
| `T-PLAN-02` | `test/integration/schedule_invariants_integration_test.dart` | quota, roster, rest, gender, idempotent regeneration |
| `T-SUB-01` | `test/integration/substitution_and_audit_integration_test.dart` | substitution, rest rejection, deficit, idempotent audit |
| `T-AUD-01` | `test/integration/shift_lifecycle_flow_integration_test.dart` | audit absence and ledger |
| `T-CAT-01` | `test/integration/catalog_management_integration_test.dart` | squad membership edits, inactive templates |
| `T-DB-01` | `test/integration/neighbor_ledger_flow_integration_test.dart` | trigger balance and delete restriction |
| `T-SEED-01` | `test/integration/database_seeder_integration_test.dart` | seed counts |
| `T-MSG-01` | `test/features/messaging/domain/usecases/build_reminder_message_test.dart` | WhatsApp copy |

## New tests required

### Swap

| ID | Case | Expected |
| :--- | :--- | :--- |
| `T-SWAP-01` | Swap two titulares on different dates, both remain eligible. | Assignments exchanged; no ledger change; log `SWAP`. |
| `T-SWAP-02` | Swap that puts one neighbor inside rest window. | Soft violation returned; apply rejected without override. |
| `T-SWAP-03` | Same swap with override + reason. | Applied; violations persisted in log; reason recorded. |
| `T-SWAP-04` | Swap into a `FEMALE_ONLY` shift with a man. | Soft violation; override path works; default rejected. |
| `T-SWAP-05` | Swap involving an audited shift. | Hard rejection. |
| `T-SWAP-06` | Swap involving a substitute. | Hard rejection (`R-HARD-08`). |

### Add / move / remove

| ID | Case | Expected |
| :--- | :--- | :--- |
| `T-EDIT-01` | Add eligible neighbor to empty slot. | Assignment inserted; status recalculated; log `ADD`. |
| `T-EDIT-02` | Add inactive neighbor. | Hard rejection. |
| `T-EDIT-03` | Add neighbor already in same shift. | Hard rejection. |
| `T-EDIT-04` | Add neighbor already in another shift same date. | Hard rejection. |
| `T-EDIT-05` | Move assignment to empty slot on another date. | Source removed, target added, no ledger, log `MOVE`. |
| `T-EDIT-06` | Move to a full shift. | Hard rejection for move; soft for over-quota add. |
| `T-EDIT-07` | Remove assignment under quota. | Removed; deficit status; log `REMOVE`; no ledger. |
| `T-EDIT-08` | Remove from audited shift. | Hard rejection. |

### Override / log

| ID | Case | Expected |
| :--- | :--- | :--- |
| `T-OVR-01` | Soft violation without override. | `Left` with violations. |
| `T-OVR-02` | Soft violation with empty reason. | `Left`; reason required. |
| `T-OVR-03` | Hard violation with override. | Still `Left`. |
| `T-LOG-01` | Successful swap writes one log row with source/target. | Row present. |
| `T-LOG-02` | Log stores violations JSON and reason. | Parsable content. |
| `T-LOG-03` | Failed change writes no log and no partial rows. | Counts unchanged. |

### Seed / scenarios

| ID | Case | Expected |
| :--- | :--- | :--- |
| `T-SEED-02` | `demoFull` counts and fixture IDs. | Deterministic. |
| `T-SEED-03` | `demoFull` has audited, pending, deficit, substitute and rest-edge cases. | Assertions per case. |
| `T-SEED-04` | `edgeGender` has women-only/men-only cases and effective support. | Assertions. |
| `T-SEED-05` | `edgeDeficit` has under-quota and no-active cases. | Assertions. |
| `T-SEED-06` | `edgeAudit` has ledger-impacted shifts. | Balances match. |
| `T-SEED-07` | `empty` has zero operational rows. | Counts zero. |
| `T-SEED-08` | Loading a scenario twice is deterministic/idempotent. | Same IDs/counts. |

### UI flows

| ID | Case | Expected |
| :--- | :--- | :--- |
| `T-UI-01` | Open â€œAjustar turnoâ€ from Today. | Sheet renders; no exception. |
| `T-UI-02` | Swap flow preview with soft warning. | Warning visible; reason field required. |
| `T-UI-03` | Swap flow hard violation. | Apply disabled. |
| `T-UI-04` | Add/remove actions update the shift. | Counts change; no overflow. |
| `T-UI-05` | Calendar future shift opens adjust editor. | Editor reachable. |
| `T-UI-06` | 320 px width. | No overflow errors. |

## Shared test harness (target)

Create `test/support/`:

- `db_harness.dart`: reset/close DB, `databaseFactoryFfi`, path helpers.
- `fixtures.dart`: deterministic template/neighbor/squad/shift builders.
- `scenario_loader.dart`: call the seed scenario without UI.
- `result.dart`: `unwrapRight`, `expectLeft<T>`.
- `ledger_assertions.dart`: balance/history assertions.
- `pump_app.dart`: widget-test wrapper with DI, theme and viewport.

Rule: integration tests should not contain 40 lines of setup each. Use the
harness.

## Definition of done for tests

- Every `T-SWAP-*`, `T-EDIT-*`, `T-OVR-*`, `T-LOG-*` has an automated test.
- Seed scenarios are deterministic and asserted.
- `flutter analyze` clean.
- Full suite green, including the existing tests.
- Manual Windows run of the swap flow succeeds.
