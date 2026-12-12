// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';

import '_audit_support.dart';

void main() {
  setUpAll(AuditHarness.initFfi);

  test('PROBE: v9 keeps overlapping global + template exceptions from v8',
      () async {
    await AuditHarness.reset();
    final path = AppDatabase.databasePathOverride!;

    final first = await AppDatabase.instance.database;
    await insertTemplate(first, 'tpl-1');
    await first.insert('schedule_exceptions', {
      'id': 'global',
      'date': '2027-01-10',
      'shift_template_id': null,
      'reason': 'Global legacy',
    });
    await first.insert('schedule_exceptions', {
      'id': 'specific',
      'date': '2027-01-10',
      'shift_template_id': 'tpl-1',
      'reason': 'Specific legacy',
    });
    await AppDatabase.instance.close();

    // Simulate a v8 database that already contains both scopes for one date.
    final raw = await databaseFactory.openDatabase(path);
    await raw.execute('PRAGMA user_version = 8');
    await raw.close();

    final migrated = await AppDatabase.instance.database;
    final rows = await migrated.query(
      'schedule_exceptions',
      columns: ['id', 'date', 'shift_template_id'],
      orderBy: 'id ASC',
    );
    final indexes = await migrated.rawQuery(
      "SELECT name, sql FROM sqlite_master WHERE type = 'index' "
      "AND name = 'idx_exceptions_unique'",
    );
    final version = await migrated.getVersion();
    print('OVERLAP version=$version rows=$rows');
    print('OVERLAP index=$indexes');

    await AppDatabase.instance.close();
    AppDatabase.databasePathOverride = null;
  });
}
