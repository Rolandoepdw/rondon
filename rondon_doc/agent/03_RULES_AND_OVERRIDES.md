# 03 — Rules, Invariants and Overrides

This is the semantic contract for scheduling and audits. Code and tests must
agree with this file. If a rule changes, update this file first, then code, then
tests.

## 1. Hard invariants (never overrideable)

| ID | Rule | Enforcement |
| :--- | :--- | :--- |
| `R-HARD-01` | A neighbor cannot appear twice in the same shift. | `UNIQUE(scheduled_shift_id, neighbor_id)` + repository validation. |
| `R-HARD-02` | A neighbor cannot be in two shifts on the same date. | Repository check on existing assignment dates. |
| `R-HARD-03` | An audited shift is read-only for assignment changes. | Repository rejects changes unless `WF-AUDIT-02` reopens it. |
| `R-HARD-04` | An inactive neighbor cannot be assigned. | Repository checks `is_active = 1`. Reactivate first. |
| `R-HARD-05` | A shift must reference an existing template. | FK `ON DELETE RESTRICT`. |
| `R-HARD-06` | Quota ≥ 1; min active between 0 and quota. | Form + DB checks. |
| `R-HARD-07` | A change is atomic: all affected rows and the change log commit or none. | `db.transaction`. |
| `R-HARD-08` | A substitute assignment cannot be swapped/moved until regularized. | Target rule; prevents dangling `substitute_for_neighbor_id`. |
| `R-HARD-09` | Ledger rows are immutable. Corrections are compensating entries. | Repository only inserts ledger rows. |
| `R-HARD-10` | The planner never overwrites an existing `(date, template)` shift. | Unique index + fill-missing. |
| `R-HARD-11` | Gender policy is hard: a man cannot enter `FEMALE_ONLY`, even with override. | Repository validation + planner filter. |
| `R-HARD-12` | A past shift cannot be replanned; it must be audited. | Repository date guard. |
| `R-HARD-13` | An audit requires a decision for every assignment and refuses `PENDIENTE`. | Repository full-map validation. |
| `R-HARD-14` | Audit only after `ends_at`, including shifts that cross midnight. | Repository clock + UI button guard. |
| `R-HARD-15` | A substitute cannot be substituted; regularize first. | Repository + UI guard. |

## 2. Soft policies (overrideable with reason)

| ID | Rule | Default message |
| :--- | :--- | :--- |
| `R-SOFT-01` | Rest: `abs(targetDate - workedDate) > minDaysBetweenShifts`. | “No cumple el descanso mínimo de N días.” |
| `R-SOFT-02` | Target quota: assignments should equal `targetQuota`; over-quota is a soft warning. | “El turno queda por encima del cupo.” |
| `R-SOFT-03` | A person should not exceed a reasonable weekly load. | Not implemented; proposal only. |

### Override contract

- The app must show every soft violation before applying.
- The operator must confirm and provide a non-empty reason.
- The operation is applied and logged in `schedule_change_log`.
- Overrides never bypass hard invariants.
- The UI must keep the warning visible on the affected shift/assignment.
- Gender, audited shifts, past shifts, same-day double booking and audited
  attendance are **not** overrideable.

### Override storage

Implemented in schema v4:

```sql
CREATE TABLE schedule_change_log (
  id TEXT PRIMARY KEY,
  action TEXT NOT NULL CHECK (action IN ('ADD','REMOVE','MOVE','SWAP','REPLACE')),
  shift_id TEXT NOT NULL,
  neighbor_id TEXT NOT NULL,
  target_shift_id TEXT,
  target_neighbor_id TEXT,
  reason TEXT,
  violations TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  FOREIGN KEY (shift_id) REFERENCES scheduled_shifts(id) ON DELETE CASCADE,
  FOREIGN KEY (neighbor_id) REFERENCES neighbors(id) ON DELETE RESTRICT,
  FOREIGN KEY (target_shift_id) REFERENCES scheduled_shifts(id) ON DELETE SET NULL,
  FOREIGN KEY (target_neighbor_id) REFERENCES neighbors(id) ON DELETE SET NULL
);
```

`violations` stores a compact JSON array of `{code, message}`. It is not used for
logic, only for audit/UI.

## 3. Date and time semantics

- `scheduled_shifts.date` is the **start date** of the shift.
- A shift may end after midnight; its date does not change.
- Rest compares start dates, not clock times.
- The same date/template pair can exist only once.
- Two templates on the same date are different shifts; one person cannot work
  both (`R-HARD-02`).
- DST is ignored for day comparisons: use UTC date difference.

## 4. Rest-period details

- Count assignments with `attendance_status` `PENDIENTE` or `PRESENTE`.
- Exclude `FALTA` rows: an absence frees the date.
- Check both directions: past and future assignments.
- Exclude the assignment being moved/swapped when evaluating that neighbor.
- For a swap, exclude **both** source assignments from both neighbors' work-date
  sets before checking the new dates.
- `minDays = 3` means a Monday shift allows the next shift on Friday, not
  Thursday.

## 5. Gender details

- `FEMALE_ONLY`: men are not eligible.
- `MALE_ONLY`: women are eligible but their effective profile becomes `SUPPORT`.
- `MIXED`: no restriction.
- The effective profile is stored per assignment; it is not the neighbor's base
  profile.

## 6. Security and quota details

- `currentCount` and `activeProfilesCount` use **effective** assignments:
  exclude `FALTA` rows.
- A shift can be `AUDITADO` and still show a deficit badge if the final
  attendance did not cover quota/security.
- Over-quota is a soft violation. `add` can keep an extra person with an override.
- Under-quota and below-minimum-active:
  - `allow_under_quota = 0` → **hard** block.
  - `allow_under_quota = 1` → allowed without override; the shift shows its
    deficit.
- Adding a person never requires an override for remaining under quota: it
  improves or preserves coverage. It only warns if it exceeds quota.
- `move` targets a vacancy; moving into a full shift is hard. `add` may overfill
  with an explicit override. This is intentional (`D-018`).

## 7. Substitute and absence semantics

| Scenario | Ledger | Assignment |
| :--- | :--- | :--- |
| Pre-announced swap (WF-PLAN-04) | No movement. | Both assignments keep `is_substitute = 0`. |
| Absence replacement (WF-PLAN-03) | Original `-1` immediately; substitute `+1` at audit. | Original `FALTA`, `balance_impacted=1`; substitute `is_substitute=1`. |
| Remove assignment without absence (WF-PLAN-07) | No movement. | Row deleted. |
| Audit titular present | No movement. | `PRESENTE`, `balance_impacted=1`. |
| Audit substitute present | `+1` once. | `PRESENTE`, `balance_impacted=1`. |
| Audit absence | `-1` once. | `FALTA`, `balance_impacted=1`. |
| Reopen audit (WF-AUDIT-02) | Compensating entries. | Reset impact, then re-audit. |

## 8. Audit lifecycle

```text
PLANIFICADO / REPLANIFICADO / DEFICIT_OPERATIVO
        |
        | audit (date <= today)
        v
    AUDITADO  (terminal by default)
        |
        | reopen with reason (target)
        v
  REPLANIFICADO / DEFICIT_OPERATIVO
```

- Audit is idempotent: repeating the same terminal action is a no-op.
- Future dates cannot be audited, and today's shift cannot be audited before
  `ends_at` (including shifts that cross midnight).
- The audit map must contain a decision for every assignment; `PENDIENTE` is not
  a valid audit decision.
- Changing a penalized `FALTA` to `PRESENTE` inserts a compensating `+1`
  `AJUSTE_MANUAL_ADMIN`; the reverse inserts `-1`. The audit never edits the
  original ledger row.
- Reopening must not delete or edit ledger rows.
- The ledger must remain explainable: original movement + compensating movement.

## 9. Change-log semantics

Every manual planning operation records:

- action (`ADD`, `REMOVE`, `MOVE`, `SWAP`, `REPLACE`),
- source shift/neighbor,
- target shift/neighbor (when applicable),
- reason (required if any soft violation),
- violations JSON,
- timestamp.

Generation does not write to the change log. Audit does not write to the change
log (it has its own ledger history). Reopen audit does.

## 10. Validation matrix for a change

| Check | Hard/Soft | When |
| :--- | :--- | :--- |
| Shift exists | Hard | all |
| Shift not audited | Hard | all |
| Neighbor exists | Hard | add/swap/move |
| Neighbor active | Hard | add/swap/move |
| Source assignment exists | Hard | remove/swap/move |
| Target assignment exists | Hard | swap |
| Target slot empty | Hard | move/add |
| No duplicate in target shift | Hard | add/swap/move |
| No other shift same date | Hard | add/swap/move |
| Not a substitute | Hard | swap/move (regularize first) |
| Rest window | Soft | add/swap/move |
| Gender policy | Soft | add/swap/move |
| Resulting security | Soft | all |
| Resulting quota | Soft | all |
| Under-quota setting | Soft | remove/swap/move out |

## 11. Override scope decision

`D-001` was narrowed after the external review: **rest** and **over-quota** are
overrideable with a reason and log. **Gender, audited shifts, past shifts,
same-day double booking, partial audits and audited attendance are hard.**

This is the current behaviour. If the operator later wants gender to be
overrideable, change `D-011`, `R-HARD-11`, the repository and the tests together.

## 12. Edge case catalogue

| ID | Case | Expected | Status |
| :--- | :--- | :--- | :--- |
| `E-01` | Shift starts at 20:00 and ends at 00:00 next day. | `date` is the start date; rest compares start dates. | DONE |
| `E-02` | Same person in two templates on one date. | Hard block. | DONE |
| `E-03` | Rest gap exactly `minDays` (e.g. 3). | Soft warning; override required. | DONE |
| `E-04` | Rest gap `minDays + 1`. | Allowed. | DONE |
| `E-05` | Prior assignment is `FALTA`. | Date is free for rest. | DONE |
| `E-06` | Neighbor deactivated after being scheduled. | Still counts as coverage; should be flagged. | GAP-010 |
| `E-07` | Template quota/gender/min-active edited after generation. | Existing shifts revalidated or warned. | GAP-011 |
| `E-08` | Change on an audited shift. | Hard block until reopen. | DONE |
| `E-09` | Swap/move a substitute. | Hard block; regularize first. | DONE |
| `E-10` | Man proposed for `FEMALE_ONLY`. | Hard block, even with override. | DONE |
| `E-11` | Move into a full shift. | Hard block; use add for over-quota. | DONE |
| `E-12` | Remove below quota with `allow_under_quota = 0`. | Hard block. With `1`, allowed. | DONE |
| `E-13` | Add over quota. | Soft quota warning; override path. | DONE |
| `E-14` | No active candidates for a shift. | `DEFICIT_OPERATIVO`, visible badge. | DONE |
| `E-15` | No candidates at all. | Shift with zero assignments, deficit. | DONE |
| `E-16` | Two generation calls at the same time. | Unique index prevents duplicates; batch may roll back. | GAP-014 |
| `E-17` | DST boundary while adding a day. | Calendar arithmetic prevents repeated date. | DONE |
| `E-18` | Clear data. | Operational data cleared; settings preserved. | DONE |
| `E-19` | Delete neighbor with ledger/history. | DB `RESTRICT`; UI should guide deactivation. | PARTIAL |
| `E-20` | Neighbor without phone. | WhatsApp individual action disabled. | DONE |
| `E-21` | Audit a future shift or before `ends_at`. | Hard block; UI hides action. | DONE |
| `E-22` | Audit an already-audited shift. | No-op, no double ledger. | DONE |
| `E-23` | Repeat a substitution. | Hard block / no double penalty. | DONE |
| `E-24` | Reload a seed scenario. | Same IDs and counts; no duplicates. | DONE |
| `E-25` | Device loss / reinstall. | No backup; history lost. | GAP-015 |
| `E-26` | Partial audit map. | Rejected; shift remains open. | DONE |
| `E-27` | Penalized absence changed to present. | Compensating `+1`; balance corrected. | DONE |
| `E-28` | Planning change on a past shift. | Hard block; audit first. | DONE |
| `E-29` | Substitute of a substitute. | Hard block; regularize first. | DONE |
| `E-30` | Inactive target in a swap. | Hard block. | DONE |
