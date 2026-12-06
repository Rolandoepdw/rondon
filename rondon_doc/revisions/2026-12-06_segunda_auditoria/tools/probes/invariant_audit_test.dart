// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';

import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/core/utils/seed_scenario.dart';
import 'package:rondon/database/app_database.dart';

import '_audit_support.dart';

class Check {
  final String name;
  final String sql;
  const Check(this.name, this.sql);
}

const checks = <Check>[
  Check(
    'balance_vs_ledger',
    '''
    SELECT n.id, n.balance, COALESCE(SUM(l.delta), 0) AS ledger_sum
    FROM neighbors n
    LEFT JOIN balance_ledger_records l ON l.neighbor_id = n.id
    GROUP BY n.id, n.balance
    HAVING n.balance != COALESCE(SUM(l.delta), 0)
    ''',
  ),
  Check(
    'audited_with_pending',
    '''
    SELECT s.id, a.neighbor_id
    FROM scheduled_shifts s
    JOIN shift_assignments a ON a.scheduled_shift_id = s.id
    WHERE s.status = 'AUDITADO' AND a.attendance_status = 'PENDIENTE'
    ''',
  ),
  Check(
    'same_day_double_booking',
    '''
    SELECT a.neighbor_id, s.date, COUNT(*) AS total
    FROM shift_assignments a
    JOIN scheduled_shifts s ON s.id = a.scheduled_shift_id
    WHERE a.attendance_status != 'FALTA'
    GROUP BY a.neighbor_id, s.date
    HAVING COUNT(*) > 1
    ''',
  ),
  Check(
    'over_quota',
    '''
    SELECT s.id, s.date, COALESCE(s.target_quota, t.target_quota) AS quota,
           COUNT(a.id) AS effective
    FROM scheduled_shifts s
    JOIN shift_templates t ON t.id = s.shift_template_id
    JOIN shift_assignments a
      ON a.scheduled_shift_id = s.id AND a.attendance_status != 'FALTA'
    GROUP BY s.id, s.date, quota
    HAVING COUNT(a.id) > quota
    ''',
  ),
  Check(
    'status_vs_coverage',
    '''
    WITH cover AS (
      SELECT s.id, s.date, s.status,
             COALESCE(s.target_quota, t.target_quota) AS quota,
             COALESCE(s.min_active_profiles, t.min_active_profiles) AS min_active,
             SUM(CASE WHEN a.id IS NOT NULL AND a.attendance_status != 'FALTA'
                      THEN 1 ELSE 0 END) AS effective,
             SUM(CASE WHEN a.id IS NOT NULL AND a.attendance_status != 'FALTA'
                            AND a.effective_operational_profile = 'ACTIVE'
                      THEN 1 ELSE 0 END) AS active
      FROM scheduled_shifts s
      JOIN shift_templates t ON t.id = s.shift_template_id
      LEFT JOIN shift_assignments a ON a.scheduled_shift_id = s.id
      GROUP BY s.id, s.date, s.status, quota, min_active
    )
    SELECT *
    FROM cover
    WHERE (status = 'DEFICIT_OPERATIVO'
           AND effective >= quota AND active >= min_active)
       OR (status IN ('PLANIFICADO', 'REPLANIFICADO')
           AND (effective < quota OR active < min_active))
    ''',
  ),
  Check(
    'snapshot_incomplete',
    '''
    SELECT id, date, template_name, start_time, end_time, target_quota,
           min_active_profiles, allowed_gender
    FROM scheduled_shifts
    WHERE template_name IS NULL OR start_time IS NULL OR end_time IS NULL
       OR target_quota IS NULL OR min_active_profiles IS NULL
       OR allowed_gender IS NULL
    ''',
  ),
  Check(
    'notification_settings_missing',
    '''
    SELECT key FROM app_settings
    WHERE key IN ('notifications_enabled', 'reminder_morning_enabled',
                  'reminder_evening_enabled')
      AND value IS NULL
    ''',
  ),
  Check(
    'min_days_invalid',
    '''
    SELECT key, value FROM app_settings
    WHERE key = 'min_days_between_shifts'
      AND CAST(value AS INTEGER) < 1
    ''',
  ),
  Check(
    'exception_duplicates',
    '''
    SELECT date, shift_template_id, COUNT(*) AS total
    FROM schedule_exceptions
    GROUP BY date, shift_template_id
    HAVING COUNT(*) > 1
    ''',
  ),
  Check(
    'exception_leaves_shift',
    '''
    SELECT e.id AS exception_id, s.id AS shift_id, s.date
    FROM schedule_exceptions e
    JOIN scheduled_shifts s ON s.date = e.date
      AND (e.shift_template_id IS NULL OR e.shift_template_id = s.shift_template_id)
    ''',
  ),
];

void main() {
  setUpAll(AuditHarness.initFfi);

  for (final scenario in SeedScenario.values) {
    test('invariants after ${scenario.name}', () async {
      await AuditHarness.reset();
      final appDatabase = AppDatabase.instance;
      try {
        await DatabaseSeeder.load(scenario, anchor: DateTime(2026, 11, 1));
        final db = await appDatabase.database;
        final counts = <String, int>{};
        for (final check in checks) {
          final rows = await db.rawQuery(check.sql);
          counts[check.name] = rows.length;
          if (rows.isNotEmpty) {
            print('${scenario.name} [${check.name}] ${rows.take(3).toList()}');
          }
        }
        print('${scenario.name}: $counts');
      } finally {
        await appDatabase.close();
      }
    });
  }
}
