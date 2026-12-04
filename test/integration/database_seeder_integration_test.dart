import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/core/utils/seed_scenario.dart';
import 'package:rondon/database/app_database.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase appDatabase;
  final anchor = DateTime(2026, 11, 1);

  setUp(() async {
    appDatabase = AppDatabase.instance;
    await appDatabase.close();
    final dbPath = await getDatabasesPath();
    await deleteDatabase(join(dbPath, 'rondon.db'));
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
    expect(deficits.length, 2);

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
