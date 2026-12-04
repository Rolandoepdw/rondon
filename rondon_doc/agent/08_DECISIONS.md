# 08 — Decisions and Open Questions

## Decisions

### D-001 — Soft rules are overrideable with reason and log

- **Status:** provisional, pending operator confirmation.
- **Decision:** The operator may override rest, gender, security, quota and
  under-quota policy after seeing a warning and entering a reason. Hard data
  invariants cannot be overridden.
- **Why:** The day-15/day-18 swap may violate the rest buffer by one day. A
  strict block would make the requested workflow impossible. The operator is the
  accountable decision-maker.
- **Consequences:** UI must show warnings; `schedule_change_log` stores reason and
  violations; tests must prove hard rules still block.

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

## Open questions for the operator

1. **Override scope:** Confirm D-001. Should gender/security also be
   overrideable, or only rest/quota? Current target allows all soft rules with a
   reason.
2. **Audit reopen:** Is reopening an audited shift required in the next
   iteration, or is “contact support / edit DB” acceptable for now?
3. **Swap substitutes:** Should a substitute be swappable later, or should the
   operator first convert them to titular? Current decision blocks it.
4. **Seed entry point:** Should scenarios be available in Settings (operator
   facing) or only in debug/tests?
5. **Change log visibility:** Is a full change-history screen required, or is a
   compact “last changes” section in the shift editor enough?
