# 01 — Scope, Actors and Jobs

## Product statement

Rondón is a local-first, single-operator application for planning, adjusting and
auditing community night-watch shifts. The operator generates a fair base plan
with one click, then adjusts individual assignments when real life changes.
Every change must remain visible, atomic and explainable.

## Actors

| Actor | Can do | Cannot do |
| :--- | :--- | :--- |
| **Operator / admin** | Everything in the app: community data, planning, manual overrides, audits, WhatsApp, data reset. | Act as a neighbor, approve their own overrides externally, sync across devices. |
| **Neighbor** | Receive WhatsApp messages, show up or miss a shift. | Log in, self-assign, self-audit. |
| **Planner (automation)** | Generate a valid base schedule from rules and data. | Mutate an existing shift, override rules, audit. |
| **AI agent (maintainer)** | Read this workbench, modify code/tests/seed, run verification, update docs. | Invent product scope without recording it here. |

## Jobs to be done

| Job ID | Job | Success looks like |
| :--- | :--- | :--- |
| J1 | Set up the neighbourhood | Neighbors, squads and templates are consistent; inactive records remain recoverable. |
| J2 | Generate a fair base plan | One action fills a date range; no quota/rest/gender/security violations. |
| J3 | Adjust the plan when reality changes | The operator can replace, swap, move, add or remove a person without breaking the rest of the plan. |
| J4 | Notify the right people | The operator can send the shift summary or an individual reminder through WhatsApp. |
| J5 | Audit what actually happened | Attendance is recorded once; balances change exactly once. |
| J6 | Correct mistakes | An audit or manual change can be corrected without hiding history. |
| J7 | Understand why | The operator can see the plan, its deficits, the ledger and (target) the change log. |
| J8 | Reset or demo the app | A deterministic scenario loads the exact cases needed for a demo or a test. |

## In scope for v1.1+ (target)

- Base generation with `fill-missing` semantics.
- Manual cross-date swap of two titular assignments.
- Manual move of a titular assignment to an empty slot.
- Manual add of an unassigned active neighbor.
- Manual remove of an assignment (leaves deficit).
- Soft-rule override with explicit confirmation and reason.
- Change log for every manual planning operation.
- Audit of past/today shifts with idempotent ledger effects.
- Deterministic seed scenarios covering normal and extreme cases.
- Test helpers for core, repository and UI flows.

## Out of scope for now

- Multi-user accounts, roles, cloud sync or collaborative editing.
- Automatic push notifications and background scheduling.
- Neighbor self-service portal.
- Vacation/unavailability date ranges (current model uses `is_active`).
- Recurring templates per weekday beyond “every day”.
- Excel/PDF export and backup/restore.
- Drag-and-drop calendar editing.
- Rebuilding a range destructively (documented as `DEFERRED`).

## Feature matrix

| Area | Capability | Status |
| :--- | :--- | :--- |
| Community | Create/edit/deactivate neighbors; recover inactive | DONE |
| Community | Create/edit squad and membership | DONE |
| Community | Create/edit/deactivate/reactivate templates | DONE |
| Community | Search and filter neighbors | DONE |
| Planning | Generate base plan for a range | DONE |
| Planning | Idempotent regeneration (no duplicates) | DONE |
| Planning | Replace an absent neighbor (penalty path) | DONE |
| Planning | Cross-date swap two titulares | DONE |
| Planning | Move assignment to empty slot | DONE |
| Planning | Add unassigned neighbor to a shift | DONE |
| Planning | Remove assignment leaving deficit | DONE |
| Planning | Override rest/gender/security/quota with reason | DONE |
| Planning | Change log | DONE (storage; UI history MISSING) |
| Planning | Destructive rebuild of a range | DEFERRED |
| Audit | Audit present/absent; update balances once | DONE |
| Audit | Correct/reopen an audit with compensating ledger | MISSING |
| Comms | WhatsApp group and individual messages | DONE |
| Comms | Track who was notified | DEFERRED |
| Data | Seed demo data | DONE (scenario-based) || Data | Clear database | DONE |
| Data | Export/import backup | DEFERRED |
| Review | Ledger history per neighbor | DONE |
| Review | Schedule change history | MISSING |
| Testing | Schedule invariant tests | DONE |
| Testing | Substitution/audit ledger tests | DONE |
| Testing | Seed scenarios for extremes | DONE |
| Testing | UI flow/widget tests | PARTIAL |

## Product principles

1. **Automation proposes, the operator disposes.** Generation never overwrites an
   existing shift. Manual edits always win over the next generation.
2. **Flexibility with traceability.** The operator may override soft rules, but
   the app must warn and record why.
3. **Data integrity is not negotiable.** Hard invariants (same person twice in a
   shift, two shifts same day, audited shift mutation) cannot be overridden.
4. **No hidden ledger effects.** Manual planning changes do not move points;
   absence/substitution and audit do.
5. **Local first.** No network dependency except the WhatsApp hand-off.
6. **Every screen must answer “what can I do now?”.** No dead ends.
