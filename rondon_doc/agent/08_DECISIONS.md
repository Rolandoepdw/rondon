# 08 — Decisions and Open Questions

## Decisions

### D-001 — Soft rules are overrideable with reason and log

- **Status:** accepted with the scope narrowed by `D-011` and `D-016`.
- **Decision:** The operator may override **rest** and **over-quota** after seeing
  a warning and entering a reason. Gender, audited shifts, past shifts, same-day
  double booking, partial audits and audited attendance are hard invariants.
- **Why:** The day-15/day-18 swap may violate the rest buffer by one day. A
  strict block would make the requested workflow impossible. The operator is the
  accountable decision-maker for rest/quota, not for gender or data integrity.
- **Consequences:** UI shows warnings; `schedule_change_log` stores reason and
  violations; tests prove hard rules still block.

### D-002 — Shift date is the start date

- **Status:** accepted.
- **Decision:** `scheduled_shifts.date` is the date on which the shift starts,
  even when it ends after midnight.
- **Why:** Templates already use `startTime`/`endTime` and the current model
  stores one date. Changing to an interval model is unnecessary for the current
  product.
- **Consequences:** Rest compares start dates. UI labels the shift by start date.

### D-003 — Generation is fill-missing, never overwrite

- **Status:** accepted.
- **Decision:** Generating a range only creates missing `(date, template)` pairs.
- **Why:** Manual changes must survive regeneration.
- **Consequences:** `WF-PLAN-09` (destructive rebuild) is a separate, explicit
  operation.

### D-004 — Planning changes do not move the ledger

- **Status:** accepted.
- **Decision:** Swap/move/add/remove do not change balances.
- **Why:** The ledger is about attendance/fairness, not administrative
  adjustments. The absence path (`WF-PLAN-03`) is the only planning operation
  that penalizes immediately.
- **Consequences:** Never call `updateBalance` from planning changes. If a manual
  adjustment must affect points, use the existing `AJUSTE_MANUAL_ADMIN` path
  explicitly.

### D-005 — Audit is terminal, corrections are compensating

- **Status:** accepted and implemented.
- **Decision:** Do not edit or delete ledger rows. Reopening an audit inserts
  compensating `AJUSTE_MANUAL_ADMIN` entries, resets `balance_impacted` and
  attendance to `PENDIENTE`, logs `REOPEN_AUDIT` with the reason and returns the
  shift to coverage status so it can be audited again.
- **Why:** The ledger must remain auditable.
- **Consequences:** `IShiftRepository.reopenShiftAudit`; UI entry point in the
  shift editor; tests prove double reversal and re-audit.

### D-006 — Swapping substitutes is blocked for now

- **Status:** accepted for this iteration.
- **Decision:** `SWAP` and `MOVE` only operate on titulares.
- **Why:** A substitute carries `substitute_for_neighbor_id`; moving it across
  shifts can leave an inconsistent reference. Regularize the substitution first.
- **Consequences:** `R-HARD-08`; UI disables the action for substitutes with an
  explanation.

### D-007 — No destructive rebuild in this iteration

- **Status:** accepted.
- **Decision:** Do not implement “regenerate from scratch” yet.
- **Why:** High risk of deleting audited/manual work; needs a retention policy.
- **Consequences:** `WF-PLAN-09` is `DEFERRED`.

### D-008 — Seed is deterministic and scenario-based

- **Status:** accepted and implemented.
- **Decision:** Replace the random seed with named scenarios and stable IDs.
- **Why:** Tests and manual QA need repeatable, extreme-case data.
- **Consequences:** `07_SEED_SCENARIOS.md` is the contract.

### D-009 — Calendar arithmetic, not duration arithmetic

- **Status:** accepted and implemented.
- **Decision:** For day offsets use `DateTime(year, month, day ± n)`. Use UTC date
  differences for “days between” comparisons.
- **Why:** `DateTime.add(Duration(days: 1))` can repeat the same calendar day when
  a DST boundary falls inside the duration. This caused duplicate seed shifts on
  2026-11-01 in a US timezone.
- **Consequences:** `SchedulePlanner`, `GenerateCycleSchedule`, `ShiftsCubit` and
  `DatabaseSeeder` use calendar arithmetic.

### D-010 — Manual changes use the no-penalty path

- **Status:** accepted and implemented.
- **Decision:** Swap/move/add/remove never write ledger rows. Only
  `executeSubstitution` (absence) and `auditShiftAttendance` do.
- **Why:** Administrative replanning must not be confused with an actual absence.
- **Consequences:** The UI labels the replacement sheet as the absence path and
  the editor as the planning path.

### D-011 — Gender policy is hard

- **Status:** accepted after external review.
- **Decision:** `FEMALE_ONLY` rejects men in planner, substitution and manual
  editor. There is no override.
- **Why:** The same rule was hard in two paths and soft in the editor. A policy
  that can be bypassed with a text reason is not a policy.
- **Consequences:** The editor blocks with `genderPolicy`; docs list it as
  `R-HARD-11`.

### D-012 — Audit after the shift ends

- **Status:** accepted after external review.
- **Decision:** A shift is audit-able only after `ends_at`; a shift crossing
  midnight ends on the next calendar day. The repository clock is injectable.
- **Why:** Auditing at 10:00 a shift that starts at 22:00 records an absence
  before it exists.
- **Consequences:** UI hides “Auditar” until `hasEnded`; tests use a fixed clock.

### D-013 — Past shifts are audited, not replanned

- **Status:** accepted after external review.
- **Decision:** `add/remove/move/swap` and absence substitution are blocked on
  past shifts. The operator audits instead.
- **Why:** Removing a person from a past shift could erase an absence without a
  ledger penalty.
- **Consequences:** `R-HARD-12`; a correction flow/reopen is the P1 path.

### D-014 — `balance` is owned by the ledger

- **Status:** accepted after external review.
- **Decision:** `updateNeighbor` never writes `balance`; only ledger triggers do.
- **Why:** A stale form entity could overwrite a newer balance.
- **Consequences:** Edit tests assert `balance == SUM(delta)` after editing.

### D-015 — Desktop data lives outside `.dart_tool`

- **Status:** accepted after external review.
- **Decision:** Windows uses `%APPDATA%/Rondon`, macOS Application Support,
  Linux XDG data. A legacy database is copied once from the old `.dart_tool`
  location when possible.
- **Why:** `flutter clean` and test resets must not delete community history.
- **Consequences:** Tests inject a temporary path through `AppDatabase.databasePathOverride`.

### D-016 — Under-quota is hard or allowed, never a fake exception

- **Status:** accepted after external review.
- **Decision:** `allow_under_quota = 0` makes under-quota/below-minimum a hard
  block. `= 1` allows it without an override reason. Adding a person never
  requires an override for remaining under quota.
- **Why:** The setting previously changed the message but not the decision.
- **Consequences:** Tests cover `allow 0/1` and add-to-deficit.

### D-017 — Immutable history and interval overlap

- **Status:** snapshot accepted and implemented; interval overlap rejected.
- **Decision:** Each `scheduled_shifts` row freezes `template_name`, `start_time`,
  `end_time`, `target_quota`, `min_active_profiles` and `allowed_gender`.
  Template edits affect only future shifts. Hourly interval overlap is not
  modelled: `minDays = 0` is forbidden (`D-020`), so two shifts cannot start on
  the same date for the same person.
- **Why:** History must not be reinterpreted, while the current product does not
  need an interval scheduler.
- **Consequences:** Schema v6 columns; `_templateForShift` reads the snapshot;
  `SchedulePlanner` and the seeder write it.

### D-018 — `add` over-quota is soft; `move` to a full shift is hard

- **Status:** accepted.
- **Decision:** `add` can overfill with an explicit override; `move` targets a
  vacancy and is rejected if the target is full.
- **Why:** The operations have different intent. `add` is “bring one more”;
  `move` is “put this person in the empty slot”.
- **Consequences:** Documented; not an inconsistency.

### D-019 — Template snapshot per shift

- **Status:** accepted and implemented.
- **Decision:** A shift stores its own copy of the template fields. Editing a
  template never changes existing shifts.
- **Why:** Historical coverage, quotas and times must remain what the operator
  decided that night.
- **Consequences:** Migration v6 backfills snapshots from the template table.

### D-020 — Minimum rest is one day

- **Status:** accepted and implemented.
- **Decision:** `min_days_between_shifts >= 1`. Zero is rejected by the
  repository and the settings UI; legacy zero values are normalized to one.
- **Why:** A person cannot cover two shifts on the same date.
- **Consequences:** No hourly interval model is needed.

### D-021 — Full change-log history screen

- **Status:** accepted and implemented.
- **Decision:** Read-only history screen with filters by shift, neighbor, action,
  date range and free text (reason, neighbor or template).
- **Why:** The log was write-only and could not be audited by the operator.
- **Consequences:** `getChangeLog` joins display names; entry points in Settings
  and in each shift editor.

### D-022 — Calendar exceptions

- **Status:** accepted and implemented (`P1` first slice).
- **Decision:** `schedule_exceptions` excludes a date for all templates or for a
  single template. The planner skips those `(date, template)` keys.
- **Why:** Holidays, weather or local events must be representable without
  deleting shifts or faking absences.
- **Consequences:** Settings → “Noches sin ronda”; duplicate date/scope rejected.

### D-023 — JSON backup and restore

- **Status:** accepted and implemented.
- **Decision:** Export every application table to a versioned JSON snapshot in
  `<database dir>/backups`. Restore validates the envelope and replaces all data
  inside one transaction. Balances are rebuilt from the ledger.
- **Why:** The operator needs a recoverable copy before destructive operations.
- **Consequences:** Idempotent restore; invalid or newer files are rejected.

### D-024 — Hard delete of a shift only without history

- **Status:** accepted and implemented.
- **Decision:** A non-audited shift with no ledger movements can be deleted;
  assignments and its change-log rows cascade. Audited shifts or shifts with
  points are rejected.
- **Why:** Deleting accounting history would make balances unexplainable.
- **Consequences:** Editor action “Eliminar turno”; backup exists before the UI
  exposes it.

### D-025 — Neighbor removal is “Dar de baja”

- **Status:** accepted and implemented.
- **Decision:** The primary action sets `is_active = 0`; reactivation sets it back
  to 1. Hard delete stays in the repository but is not exposed.
- **Why:** History and balances must survive a neighbor leaving the roster.
- **Consequences:** Detail page icon and confirmation adapt to the current state.

### D-026 — Notifications and `EN_CURSO` remain deferred

- **Status:** deferred to the next iteration.
- **Decision:** Do not claim a real reminder scheduler yet. The app only stores
  preferred times. A future iteration must add platform permissions, timezone
  scheduling, persistence across restarts, tap routing and tests.
- **Why:** This is a platform integration, not a core scheduling rule.
- **Consequences:** `EN_CURSO` stays unused until a real open/close lifecycle
  exists.

## Resolved questions

1. Template history: snapshot per shift (`D-019`).
2. Audit reopen: implemented with compensations (`D-005`).
3. Interval rest: `minDays = 0` forbidden; no hourly model (`D-020`).
4. Change log visibility: full filtered screen (`D-021`).
5. Product scope: exceptions, backup, shift delete and neighbor deactivation are
   implemented (`D-022`..`D-025`).

## Open questions

1. Notifications / `EN_CURSO`: choose the platform scope and whether reminders
   must fire with the app closed. Deferred by `D-026`.
