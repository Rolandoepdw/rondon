# 04 — UI Contracts and Entry Points

The UI must make every workflow reachable. A capability that exists only in the
repository is not a product capability.

## 1. Navigation

| Surface | Contract |
| :--- | :--- |
| Desktop ≥ 900 px | Left rail: brand, Hoy, Calendario, Comunidad, Ajustes, local-data status. |
| Mobile | Bottom navigation with the same four destinations. |
| Page headers | Date/context, title, one-line purpose, primary action. |
| Messages | One global snackbar listener for `ShiftsCubit`; no duplicate listeners per page. |

## 2. Today (`HomePage`)

Required elements:

- Date eyebrow + greeting.
- Coverage summary: covered slots, people, deficits.
- Today's shift tickets.
- Pending audit panel (desktop sidebar, mobile after today's shifts).
- Plan button (range picker).
- Refresh.

Shift ticket actions:

| Action | Contract | Current |
| :--- | :--- | :--- |
| Member chip | Opens replacement sheet for that assignment (absence path). | DONE |
| WhatsApp | Opens group/individual message sheet. | DONE |
| Auditar | Opens audit page if not audited. | DONE |
| Ajustar | Opens the manual planning editor (swap/move/add/remove). | DONE |
| Déficit badge | Visible if under quota/security. | DONE |
| Override badge | Visible if a soft override was used. | MISSING |

## 3. Calendar (`CalendarPage`)

Required elements:

- Month grid with status dots.
- Selected-day panel with shift details.
- Plan button.
- Audit action only for today/past, not future.
- Entry point to adjust a future shift.

Target: selecting a future shift opens the same manual planning editor used from
Today.

## 4. Community (`NeighborsPage`)

Tabs: Vecinos, Cuadrillas, Plantillas.

Required:

- Search by name/phone.
- Filters: all, active, debt.
- Inactive neighbors visible with a reactivation path.
- Squad membership edit persists.
- Inactive templates visible and reactivatable.
- Neighbor detail shows ledger history and current assignments (target).

## 5. Audit (`AuditShiftPage`)

Required:

- Header with shift, date, time, quota/security state.
- Present/Falta selector per assignment.
- Impact preview (`+1`, `-1`, no change).
- Notes.
- Confirmation.
- After audit: read-only view.
- Target: “Reabrir auditoría” with reason and compensating ledger.

## 6. Manual planning editor (target)

Entry points: “Ajustar” on Today/Calendar shift, member chip long-press/menu.

### Layout

```text
┌ Ajustar turno · Jue 15 · Turno Temprano ─────────────┐
│ 3/3 puestos · 2 activos · Planificado                │
│                                                       │
│ [Asignar alguien]                                     │
│                                                       │
│ X  Persona A   Activo   Titular   [Quitar] [Mover] [Intercambiar] │
│ Y  Persona B   Apoyo    Titular   ...                 │
│ ...                                                   │
│                                                       │
│ Cambios recientes (target change log)                 │
└───────────────────────────────────────────────────────┘
```

### Actions

| Action | Preconditions | Result |
| :--- | :--- | :--- |
| Asignar alguien | Shift not audited; neighbor active. | Candidate picker; preview violations; apply. |
| Quitar | Shift not audited. | Confirm; recalculate deficit; log. |
| Mover | Shift not audited; assignment is titular. | Target shift picker with vacancy; preview; apply. |
| Intercambiar | Both shifts not audited; both assignments titular. | Target assignment picker; preview; apply. |

### Target picker contract

- Search/list existing shifts in a ±60-day window.
- Group by date, show template/time and current coverage.
- For “Mover”: only shifts with `currentCount < targetQuota`.
- For “Intercambiar”: show assigned people; tapping one selects it.
- Show a warning if the target shift is the same date.
- Disable audited shifts.

### Preview contract

Show:

- Hard violations → red, apply disabled.
- Soft violations → amber, apply enabled only after reason is entered.
- Summary of before/after for both shifts.
- “Aplicar con override” button when needed.

## 7. Replacement sheet (absence path)

Existing behaviour stays:

- Candidate list with balance, effective profile, last shift.
- “Asignar” triggers absence substitution and `-1` to the original.
- “Dejar vacante” respects `allow_under_quota`.
- Add a visible note that this path penalizes the absent neighbor, to avoid
  confusing it with the no-penalty swap/move editor.

## 8. Settings (`SettingsPage`)

Required:

- Rest days.
- Allow under-quota.
- Reminder times.
- Seed scenario selector (target).
- Clear data.
- Version/privacy note.

## 9. States

Every data-driven surface must define:

| State | Contract |
| :--- | :--- |
| Loading | Skeleton or centered progress; never a blank screen. |
| Empty | Explain what is missing and the next action. |
| Error | Human-readable cause + retry. |
| Partial | Show data that exists; do not replace with a full error. |
| Deficit | Visible badge and explanation; not hidden after audit. |
| Override | Visible marker and reason (target). |

## 10. Responsive and accessibility

- Touch targets ≥ 44 px.
- No horizontal overflow at 320 px.
- Text contrast meets WCAG AA on the dark palette.
- Every icon-only action has a tooltip/semantic label.
- Dialogs are scrollable on small screens.
- No action depends on hover.

## 11. Current UI gaps

- `GAP-UI-01`: manual planning editor — DONE.
- `GAP-UI-02`: swap/move/add/remove actions — DONE.
- `GAP-UI-03`: override reason dialog — DONE.
- `GAP-UI-04`: change-log view — MISSING.
- `GAP-UI-05`: audit reopen action — MISSING.
- `GAP-UI-06`: seed scenario selector — DONE.
