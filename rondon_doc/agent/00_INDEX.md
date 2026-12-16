# Rondón — Agent Workbench

> This directory is **not** user documentation. It is the working memory and
> execution plan for AI agents maintaining Rondón. The public documentation is
> updated separately, only when the operator asks for it.

## How to read this workbench

1. Read `01_SCOPE_AND_ACTORS.md` to know what the product is and is not.
2. Read `02_WORKFLOWS.md` before changing any user-facing flow.
3. Read `03_RULES_AND_OVERRIDES.md` before touching scheduling, swaps,
   substitutions, audits or balances.
4. Read `05_GAP_ANALYSIS.md` to know what is missing and what is next.
5. Read `06_TEST_MATRIX.md` and `07_SEED_SCENARIOS.md` before adding tests or
   changing the seed.
6. Record every non-trivial decision in `08_DECISIONS.md`.

## Source-of-truth order

When documents disagree, use this order:

1. **Current runtime behaviour**: `lib/` + tests. This is what the app does now.
2. **Target behaviour**: this workbench. This is what the app must do next.
3. **Public docs**: `README.md` and `rondon_doc/01..08`. These describe the
   product for humans and may lag behind the workbench.

If code and target behaviour disagree, do not “fix the doc” to match the bug.
Add or update a `GAP-*` entry, implement, and test.

## Conventions

- Workflow IDs: `WF-<AREA>-<NN>`.
- Rule IDs: `R-HARD-<NN>`, `R-SOFT-<NN>`.
- Gap IDs: `GAP-<NNN>`.
- Test IDs: `T-<AREA>-<NN>`.
- Decision IDs: `D-<NNN>`.
- Status values: `DONE`, `PARTIAL`, `MISSING`, `DEFERRED`, `BLOCKED`.
- Priorities: `P0` (this iteration), `P1` (next), `P2` (later).
- File pointers use repository-relative paths.

## Update protocol

When work happens:

1. Update the affected workflow status.
2. Add or update a `GAP-*` entry if behaviour is still incomplete.
3. Add or update the test row in `06_TEST_MATRIX.md`.
4. Add a decision if the change is not obvious.
5. Keep entries short. Link to code, do not paste code.

## Current iteration

- **Iteration:** Fourth audit remediation (schema v9).
- **Goal:** guarantee ledger triggers/indexes and balances on migrated databases, normalize legacy exceptions on restore, preserve substitute metadata and single ledger impact in v2 consolidation, isolate pending-audit pagination from dashboard refreshes, and give migration conflicts a recoverable startup screen.
- **Status:** T4-01..T4-06 closed with regression tests and recovery UI. Residual debt remains S-18 (complete v1/v3/v4/v6/v7 fixtures), S-22 (domain error mapping) and product policy for automatic conflict resolution.
- **Review response:** `rondon_doc/revisions/2026-12-16_cuarta_auditoria/09_RESPUESTA_AGENTE.md`.
- **Non-goal for this iteration:** public/user documentation rewrite, cloud sync,
  multi-user, automatic push notifications.

## Fast commands

```bash
flutter analyze
flutter test
flutter test --no-pub test/integration/schedule_invariants_integration_test.dart
flutter run -d windows
```

Windows requires Developer Mode for plugin symlinks. See `README.md`.

## Related memory

The agent must use Engram (`mem_save`, `mem_session_summary`) for discoveries,
decisions and session closure. This workbench is the durable plan; Engram is the
cross-session recall layer.
