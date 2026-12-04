import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/core/utils/seed_scenario.dart';
import 'package:rondon/database/app_database.dart';

import '../support/db_harness.dart';

void main() {
  setUpAll(DbHarness.initFfi);

  late AppDatabase appDatabase;
  final anchor = DateTime(2026, 11, 1);

  setUp(() async {
    await DbHarness.reset();
    appDatabase = AppDatabase.instance;
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('demoFull is deterministic and covers the main edge cases', () async {
    await DatabaseSeeder.load(SeedScenario.demoFull, anchor: anchor);
    final db = await appDatabase.database;

    expect((await db.query('shift_templates')).length, 3);
    expect((await db.query('base_squads')).length, 6);
    expect((await db.query('neighbors')).length, 30);
    expect((await db.query('scheduled_shifts')).length, 12);
    expect((await db.query('shift_assignments')).length, 34);

    final inactive = await db.query('neighbors', where: 'is_active = 0');
    expect(inactive.single['id'], 'n-022');

    final absences = await db.query(
      'shift_assignments',
      where: 'attendance_status = ?',
      whereArgs: ['FALTA'],
    );
    expect(absences.isNotEmpty, true);

    final substitutes = await db.query(
      'shift_assignments',
      where: 'is_substitute = 1',
    );
    expect(substitutes.isNotEmpty, true);

    final deficits = await db.query(
      'scheduled_shifts',
      where: 'status = ?',
      whereArgs: ['DEFICIT_OPERATIVO'],
    );
    expect(deficits.length, 1);

    final n002 = await _balance(db, 'n-002');
    final n009 = await _balance(db, 'n-009');
    final n013 = await _balance(db, 'n-013');
    expect(n002, -3); // -2 initial + -1 absence
    expect(n009, 1); // substitute coverage
    expect(n013, 2); // initial credit
  });

  test('edge scenarios load their specific cases', () async {
    await DatabaseSeeder.load(SeedScenario.edgeRest, anchor: anchor);
    final db = await appDatabase.database;
    expect((await db.query('scheduled_shifts')).length, 6);
    final freedDate = await db.query(
      'shift_assignments',
      where: 'neighbor_id = ? AND attendance_status = ?',
      whereArgs: ['n-r6', 'FALTA'],
    );
    expect(freedDate.length, 1);

    await DatabaseSeeder.load(SeedScenario.edgeGender, anchor: anchor);
    final womenInMenOnly = await db.query(
      'shift_assignments',
      where: 'neighbor_id = ? AND effective_operational_profile = ?',
      whereArgs: ['n-g2', 'SUPPORT'],
    );
    expect(womenInMenOnly, isNotEmpty);

    await DatabaseSeeder.load(SeedScenario.edgeDeficit, anchor: anchor);
    final underQuota = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['allow_under_quota'],
    );
    expect(underQuota.single['value'], '0');
    expect(
      (await db.query(
        'scheduled_shifts',
        where: 'status = ?',
        whereArgs: ['DEFICIT_OPERATIVO'],
      )).length,
      3,
    );
  });

  test('empty clears operational data and resets settings', () async {
    await DatabaseSeeder.load(SeedScenario.demoFull, anchor: anchor);
    await DatabaseSeeder.load(SeedScenario.empty, anchor: anchor);
    final db = await appDatabase.database;

    for (final table in [
      'neighbors',
      'base_squads',
      'shift_templates',
      'scheduled_shifts',
      'shift_assignments',
      'balance_ledger_records',
      'schedule_change_log',
    ]) {
      expect((await db.query(table)).length, 0, reason: table);
    }

    final minDays = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['min_days_between_shifts'],
    );
    final underQuota = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: ['allow_under_quota'],
    );
    expect(minDays.single['value'], '3');
    expect(underQuota.single['value'], '1');
  });

  test('every seed status matches its derived coverage', () async {
    for (final scenario in [
      SeedScenario.demoFull,
      SeedScenario.edgeRest,
      SeedScenario.edgeGender,
      SeedScenario.edgeDeficit,
      SeedScenario.edgeAudit,
    ]) {
      await DatabaseSeeder.load(scenario, anchor: anchor);
      final db = await appDatabase.database;
      final rows = await db.rawQuery('''
        SELECT s.id, s.status, t.target_quota, t.min_active_profiles,
          (SELECT COUNT(*) FROM shift_assignments a
           WHERE a.scheduled_shift_id = s.id AND a.attendance_status != 'FALTA') AS effective,
          (SELECT COUNT(*) FROM shift_assignments a
           WHERE a.scheduled_shift_id = s.id AND a.attendance_status != 'FALTA'
             AND a.effective_operational_profile = 'ACTIVE') AS active
        FROM scheduled_shifts s
        JOIN shift_templates t ON s.shift_template_id = t.id
      ''');
      for (final row in rows) {
        if (row['status'] == 'AUDITADO') continue;
        final effective = row['effective'] as int;
        final active = row['active'] as int;
        final quota = row['target_quota'] as int;
        final minActive = row['min_active_profiles'] as int;
        final expected = effective >= quota && active >= minActive
            ? 'PLANIFICADO'
            : 'DEFICIT_OPERATIVO';
        expect(
          row['status'],
          expected,
          reason: '${scenario.name} ${row['id']} status vs coverage',
        );
      }
    }
  });
}

Future<int> _balance(Database db, String neighborId) async {
  final rows = await db.query(
    'neighbors',
    columns: ['balance'],
    where: 'id = ?',
    whereArgs: [neighborId],
  );
  return rows.single['balance'] as int;
}
