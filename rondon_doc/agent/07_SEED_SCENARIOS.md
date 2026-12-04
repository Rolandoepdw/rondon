# 07 — Seed Scenarios and Fixtures

> **Status:** implemented. `SeedScenario` lives in
> `lib/core/utils/seed_scenario.dart`; loader in
> `lib/core/utils/database_seeder.dart`; tests in
> `test/integration/database_seeder_integration_test.dart`; operator picker in
> Ajustes → Datos locales.

The seed exists to make every workflow testable and demoable. It is not
decoration. It must be deterministic, assertable and complete.

## Problems with the current seed

- Uses `Random()` without a seed; names, genders, profiles and balances change
  every run.
- Names can contradict gender (a “Pedro” can be female), which confuses manual QA.
- Only one scenario; no audited shifts, pending audits, deficits, substitutes,
  rest-edge cases or gender-edge cases.
- 60 neighbors is good for volume but not enough for targeted cases.
- No stable IDs; tests cannot reference fixtures.

## Seed API (target)

```dart
enum SeedScenario {
  demoFull,     // complete demo, every feature visible
  edgeRest,     // rest-boundary cases
  edgeGender,   // female-only / male-only / support cases
  edgeDeficit,  // under-quota and security deficits
  edgeAudit,    // audited shifts with ledger history
  empty,        // no operational data
}

abstract class DatabaseSeeder {
  static Future<void> load(SeedScenario scenario, {bool clear = true});
  static Future<void> clearDatabase();
}
```

- Every scenario uses stable IDs (`n-001`, `tpl-early`, `squad-a`, `shift-2026-11-15-early`).
- `created_at` values are fixed strings where relevant.
- Scenario loader is usable from tests and from Settings.
- Loading a scenario clears first by default.

## Scenario: `demoFull`

Purpose: demo the whole app and cover the happy path + most edge cases.

### Templates

| ID | Name | Time | Policy | Quota | Min active |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `tpl-early` | Turno Temprano | 20:00–00:00 | MIXED | 3 | 1 |
| `tpl-dawn` | Turno Madrugada | 00:00–04:00 | MALE_ONLY | 3 | 1 |
| `tpl-women` | Turno Especial | 18:00–22:00 | FEMALE_ONLY | 2 | 1 |

### Squads

- `squad-a` “Las Rosas” linked to `tpl-early`, 3 members.
- `squad-b` “La Plaza” linked to `tpl-dawn`, 3 members.
- `squad-c` “Los Olmos” linked to `tpl-women`, 2 women.
- `squad-d` “Rotación general”, 3 mixed members, no template.

### Neighbors (minimum 30, stable IDs)

Cover:

- 3 active men, 3 active women, 2 support profiles.
- 1 inactive neighbor (should never be scheduled).
- 1 debtor with balance `-2`.
- 1 creditor with balance `+2`.
- 1 neighbor with notes.
- 1 neighbor in each squad.
- 1 neighbor with no phone.
- 1 woman in a male-only shift as `SUPPORT` (historical assignment).

### Shifts

Relative to a fixed anchor date `A` (the scenario loader receives `anchor` so the
demo always looks current):

| ID | Date | Template | State | Content |
| :--- | :--- | :--- | :--- | :--- |
| `shift-A-1-early` | A−1 | early | AUDITADO | one absence `-1`, two present |
| `shift-A-1-dawn` | A−1 | dawn | AUDITADO | all present |
| `shift-A-2-early` | A−2 | early | AUDITADO | one substitute present `+1` |
| `shift-today-early` | A | early | PLANIFICADO | full quota |
| `shift-today-dawn` | A | dawn | DEFICIT_OPERATIVO | 2/3, active minimum met |
| `shift-today-women` | A | women | PLANIFICADO | 2/2 |
| `shift-A+1-early` | A+1 | early | PLANIFICADO | contains a rest-edge candidate |
| `shift-A+1-dawn` | A+1 | dawn | PLANIFICADO | |
| `shift-A+2-early` | A+2 | early | PLANIFICADO | |
| `shift-A+3-women` | A+3 | women | PLANIFICADO | |
| `shift-A+10-early` | A+10 | early | PLANIFICADO | swap target for day 15/18 demo |

Ledger: absence/substitute rows consistent with the audited shifts; balances
updated by triggers.

### Required assertions

- The inactive neighbor is not assigned.
- At least one `FALTA` row and one `is_substitute=1` row exist.
- At least one shift has `currentCount < targetQuota`.
- At least one shift has `activeProfilesCount == minActiveProfiles`.
- At least one woman in a `MALE_ONLY` shift has effective profile `SUPPORT`.
- A swap between two future shifts can be demonstrated.
- Balances match the ledger.

## Scenario: `edgeRest`

- Neighbor X assigned on `A`.
- Candidate Y assigned on `A+1`, `A+2`, `A+3` (near boundaries).
- Candidate Z assigned on `A+4` (exactly `minDays+1`, eligible).
- Neighbor W with `FALTA` on `A+1` (date freed).
- Shift on `A` and shift on `A+1` for the same template to test same-day.
- Assertions: rest check accepts/rejects the exact boundaries.

## Scenario: `edgeGender`

- `FEMALE_ONLY` shift with 2 women.
- `MALE_ONLY` shift with 2 men + 1 woman (support).
- `MIXED` shift.
- A man proposed for `FEMALE_ONLY` (soft violation).
- A woman proposed for `MALE_ONLY` (allowed, support).
- Assertions: effective profiles and eligibility.

## Scenario: `edgeDeficit`

- Shift with no active candidates (all support).
- Shift with 0 assignments.
- Shift with 1/3 and no candidates.
- `allow_under_quota = 0` and `= 1` variants.
- Assertions: status `DEFICIT_OPERATIVO`, UI badges, override path.

## Scenario: `edgeAudit`

- Audited shift with absence `-1`.
- Audited shift with substitute `+1`.
- Audited shift with both.
- Repeated audit call is a no-op.
- Balances match ledger.
- Target: reopen audit scenario (P1).

## Scenario: `empty`

- No templates, squads, neighbors, shifts or ledger.
- Used for empty-state screens and onboarding tests.

## Settings variants

- `min_days_between_shifts`: 3 default; `edgeRest` may use 0 and 3.
- `allow_under_quota`: 1 default; `edgeDeficit` uses both.
- Notification times: fixed `08:00` / `20:00`.

## UI entry point

Settings → Datos locales → “Cargar escenario” with a dropdown/list:

- Demo completo
- Descanso (bordes)
- Género
- Déficit
- Auditoría
- Vacío
- Limpiar todo

Each action requires confirmation and refreshes all cubits.

## Non-goals

- Seed must not depend on the current clock except through an explicit `anchor`
  parameter.
- Seed must not use `Random()` without a fixed seed.
- Seed must not create data that violates hard invariants.
