// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';

import '_audit_support.dart';

void main() {
  setUpAll(AuditHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late ShiftRepositoryImpl repository;

  setUp(() async {
    await AuditHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    repository = ShiftRepositoryImpl(appDatabase: appDatabase);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('PROBE: broad history load scales with N+1 queries', () async {
    for (var t = 0; t < 3; t++) {
      await insertTemplate(db, 'tpl-$t', quota: 1);
    }
    for (var n = 0; n < 12; n++) {
      await insertNeighbor(db, 'n-$n', name: 'Neighbor $n');
    }

    final start = DateTime(2025, 1, 1);
    for (var day = 0; day < 100; day++) {
      final date = DateTime(start.year, start.month, start.day + day);
      for (var t = 0; t < 3; t++) {
        final shiftId = 's-$day-$t';
        await insertShift(db, shiftId, dateString(date), 'tpl-$t');
        await insertAssignment(
          db,
          'a-$day-$t',
          shiftId,
          'n-${(day + t) % 12}',
        );
      }
    }

    final stopwatch = Stopwatch()..start();
    final result = await repository.getShiftsByDateRange(
      DateTime(2000),
      DateTime(2030),
    );
    stopwatch.stop();
    print(
      'PERF shifts=${result.fold((f) => 'LEFT:${f.message}', (v) => v.length)} '
      'elapsedMs=${stopwatch.elapsedMilliseconds}',
    );
  });
}
