// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/core/utils/seed_scenario.dart';
import 'package:rondon/database/app_database.dart';

import '_review_support.dart';

class _Check {
  final String name;
  final String severity;
  final String sql;
  const _Check(this.name, this.severity, this.sql);
}

const checks = <_Check>[
  _Check(
    'balance_vs_ledger',
    'CRITICAL',
    '''
    SELECT n.id AS neighbor_id, n.full_name, n.balance,
           COALESCE(SUM(l.delta), 0) AS ledger_sum
    FROM neighbors n
    LEFT JOIN balance_ledger_records l ON l.neighbor_id = n.id
    GROUP BY n.id, n.full_name, n.balance
    HAVING n.balance != COALESCE(SUM(l.delta), 0)
    ''',
  ),
  _Check(
    'audited_with_pending',
    'CRITICAL',
    '''
    SELECT s.id AS shift_id, s.date, a.neighbor_id
    FROM scheduled_shifts s
    JOIN shift_assignments a ON a.scheduled_shift_id = s.id
    WHERE s.status = 'AUDITADO' AND a.attendance_status = 'PENDIENTE'
    ''',
  ),
  _Check(
    'same_day_double_booking',
    'CRITICAL',
    '''
    SELECT a.neighbor_id, s.date, COUNT(*) AS effective_assignments,
           GROUP_CONCAT(s.id) AS shift_ids
    FROM shift_assignments a
    JOIN scheduled_shifts s ON s.id = a.scheduled_shift_id
    WHERE a.attendance_status != 'FALTA'
    GROUP BY a.neighbor_id, s.date
    HAVING COUNT(*) > 1
    ''',
  ),
  _Check(
    'over_quota',
    'HIGH',
    '''
    SELECT s.id AS shift_id, s.date, t.target_quota, COUNT(a.id) AS effective
    FROM scheduled_shifts s
    JOIN shift_templates t ON t.id = s.shift_template_id
    JOIN shift_assignments a
      ON a.scheduled_shift_id = s.id AND a.attendance_status != 'FALTA'
    GROUP BY s.id, s.date, t.target_quota
    HAVING COUNT(a.id) > t.target_quota
    ''',
  ),
  _Check(
    'status_vs_derived_coverage',
    'HIGH',
    '''
    WITH cover AS (
      SELECT s.id AS shift_id, s.date, s.status,
             t.target_quota, t.min_active_profiles,
             SUM(CASE WHEN a.id IS NOT NULL AND a.attendance_status != 'FALTA'
                      THEN 1 ELSE 0 END) AS effective,
             SUM(CASE WHEN a.id IS NOT NULL AND a.attendance_status != 'FALTA'
                            AND a.effective_operational_profile = 'ACTIVE'
                      THEN 1 ELSE 0 END) AS active
      FROM scheduled_shifts s
      JOIN shift_templates t ON t.id = s.shift_template_id
      LEFT JOIN shift_assignments a ON a.scheduled_shift_id = s.id
      GROUP BY s.id, s.date, s.status, t.target_quota, t.min_active_profiles
    )
    SELECT *
    FROM cover
    WHERE (status = 'DEFICIT_OPERATIVO'
           AND effective >= target_quota
           AND active >= min_active_profiles)
       OR (status IN ('PLANIFICADO', 'REPLANIFICADO')
           AND (effective < target_quota OR active < min_active_profiles))
    ''',
  ),
  _Check(
    'inactive_neighbor_future_shift',
    'MEDIUM',
    '''
    SELECT s.id AS shift_id, s.date, a.neighbor_id, n.full_name
    FROM shift_assignments a
    JOIN neighbors n ON n.id = a.neighbor_id
    JOIN scheduled_shifts s ON s.id = a.scheduled_shift_id
    WHERE n.is_active = 0
      AND a.attendance_status != 'FALTA'
      AND s.date >= date('now')
      AND s.status != 'AUDITADO'
    ''',
  ),
  _Check(
    'audited_in_the_future',
    'HIGH',
    '''
    SELECT id, date FROM scheduled_shifts
    WHERE status = 'AUDITADO' AND date > date('now')
    ''',
  ),
  _Check(
    'substitute_shape',
    'CRITICAL',
    '''
    SELECT * FROM shift_assignments
    WHERE (is_substitute = 0 AND substitute_for_neighbor_id IS NOT NULL)
       OR (is_substitute = 1 AND substitute_for_neighbor_id IS NULL)
    ''',
  ),
  _Check(
    'orphan_change_log',
    'MEDIUM',
    '''
    SELECT c.* FROM schedule_change_log c
    LEFT JOIN scheduled_shifts s ON s.id = c.shift_id
    WHERE s.id IS NULL
    ''',
  ),
  _Check(
    'ledger_without_neighbor',
    'CRITICAL',
    '''
    SELECT l.* FROM balance_ledger_records l
    LEFT JOIN neighbors n ON n.id = l.neighbor_id
    WHERE n.id IS NULL
    ''',
  ),
];

Future<int> _run(Database db, _Check check) async {
  final rows = await db.rawQuery(check.sql);
  if (rows.isEmpty) return 0;
  print('  [${check.severity}] ${check.name}: ${rows.length} row(s)');
  for (final row in rows.take(5)) {
    print('    $row');
  }
  if (rows.length > 5) {
    print('    ... ${rows.length - 5} more');
  }
  return rows.length;
}

void main() {
  setUpAll(ReviewHarness.initFfi);

  for (final scenario in SeedScenario.values) {
    test('invariants after seeding ${scenario.name}', () async {
      await ReviewHarness.reset();
      final appDatabase = AppDatabase.instance;
      try {
        await DatabaseSeeder.load(scenario, anchor: DateTime(2026, 11, 1));
        final db = await appDatabase.database;
        final counts = <String, int>{};
        for (final check in checks) {
          counts[check.name] = await _run(db, check);
        }
        print('SCENARIO ${scenario.name}: $counts');
      } finally {
        await appDatabase.close();
      }
    });
  }
}
