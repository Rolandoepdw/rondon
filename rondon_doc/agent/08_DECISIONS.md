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

- **Status:** accepted; reopen is `P1`.
- **Decision:** Do not edit or delete ledger rows. Reopening an audit inserts
  compensating `AJUSTE_MANUAL_ADMIN` entries and resets the impact flags.
- **Why:** The ledger must remain auditable.
- **Consequences:** `WF-AUDIT-02` needs its own tests before implementation.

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

### D-017 — Immutable history and interval overlap are P1 model changes

- **Status:** deferred.
- **Decision:** R-08 (template snapshot) and R-11 (hourly interval overlap)
  require a schema/model decision and are not patched in this pass.
- **Why:** Adding snapshot columns or a time-interval model changes the data
  contract and needs migration tests.
- **Consequences:** Recorded in `05_GAP_ANALYSIS.md`; do not treat as fixed.

### D-018 — `add` over-quota is soft; `move` to a full shift is hard

- **Status:** accepted.
- **Decision:** `add` can overfill with an explicit override; `move` targets a
  vacancy and is rejected if the target is full.
- **Why:** The operations have different intent. `add` is “bring one more”;
  `move` is “put this person in the empty slot”.
- **Consequences:** Documented; not an inconsistency.

## Open questions for the operator

1. **Template history:** should editing a template affect only future shifts
   (snapshot/versions) or should the operator accept that history is
   reinterpreted? Current code reinterprets; `D-017` defers the fix.
2. **Audit reopen:** is reopening an audited shift required in the next
   iteration? Current code is terminal; `GAP-025` proposes compensating entries.
3. **Interval rest:** should `minDays = 0` be allowed at all? If yes, we need
   hourly overlap checks (`GAP-024`).
4. **Change log visibility:** full history screen or compact last-changes section
   in the shift editor? `GAP-030`.
5. **Product scope:** holidays/no-patrol nights, backup/export and hard delete of
   shifts remain outside the current slice.
