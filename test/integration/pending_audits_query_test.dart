import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';

import '../support/db_harness.dart';
import '../support/shift_fixtures.dart';

void main() {
  setUpAll(DbHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late ShiftRepositoryImpl repository;

  setUp(() async {
    await DbHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    repository = ShiftRepositoryImpl(
      appDatabase: appDatabase,
      now: () => DateTime(2026, 12, 12, 10),
    );
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test(
    'pending audits apply the end boundary in SQL and paginate total',
    () async {
      await insertTemplate(
        db,
        'tpl-morning',
        startTime: '00:00',
        endTime: '04:00',
      );
      await insertTemplate(
        db,
        'tpl-night',
        startTime: '20:00',
        endTime: '00:00',
      );
      await insertTemplate(
        db,
        'tpl-late',
        startTime: '20:00',
        endTime: '12:00',
      );

      // Ended today: pending.
      await insertShift(db, 'morning-today', '2026-12-12', 'tpl-morning');
      // Starts tonight: not pending.
      await insertShift(db, 'night-today', '2026-12-12', 'tpl-night');
      // Ended yesterday: pending.
      await insertShift(db, 'morning-yesterday', '2026-12-11', 'tpl-morning');
      // Overnight from yesterday ending at 00:00 today: pending.
      await insertShift(db, 'night-yesterday', '2026-12-11', 'tpl-night');
      // Overnight from yesterday ending at 12:00 today: still running.
      await insertShift(db, 'late-yesterday', '2026-12-11', 'tpl-late');
      // Audited: never pending.
      await insertShift(
        db,
        'audited',
        '2026-12-10',
        'tpl-morning',
        status: 'AUDITADO',
      );
      // Future shift: not pending.
      await insertShift(db, 'future', '2026-12-13', 'tpl-morning');

      final countOnly = await repository.getPendingAudits(limit: 0);
      final countValue = countOnly.getOrElse(() => throw StateError('failed'));
      expect(countValue.total, 3);
      expect(countValue.shifts, isEmpty);

      final first = await repository.getPendingAudits(limit: 2);
      final firstPage = first.getOrElse(() => throw StateError('failed'));
      expect(firstPage.total, 3);
      expect(firstPage.shifts.length, 2);
      final firstIds = firstPage.shifts.map((shift) => shift.id).toSet();

      final second = await repository.getPendingAudits(limit: 2, offset: 2);
      final secondPage = second.getOrElse(() => throw StateError('failed'));
      expect(secondPage.total, 3);
      expect(secondPage.shifts.length, 1);
      final allIds = {
        ...firstIds,
        ...secondPage.shifts.map((shift) => shift.id),
      };
      expect(allIds, {'morning-today', 'morning-yesterday', 'night-yesterday'});
    },
  );

  test('pending audit count and page stay fast with 2200 shifts', () async {
    await insertTemplate(db, 'tpl-1');
    final start = DateTime(2020, 1, 1);
    await db.transaction((txn) async {
      for (var day = 0; day < 2200; day++) {
        final date = DateTime(start.year, start.month, start.day + day);
        final dateText =
            '${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}';
        await txn.insert('scheduled_shifts', {
          'id': 's-$day',
          'date': dateText,
          'shift_template_id': 'tpl-1',
          'status': 'PLANIFICADO',
        });
      }
    });

    final stopwatch = Stopwatch()..start();
    final countResult = await repository.getPendingAudits(limit: 0);
    final countPage = countResult.getOrElse(() => throw StateError('failed'));
    final pageResult = await repository.getPendingAudits(limit: 20);
    final page = pageResult.getOrElse(() => throw StateError('failed'));
    stopwatch.stop();

    expect(countPage.total, 2200);
    expect(countPage.shifts, isEmpty);
    expect(page.total, 2200);
    expect(page.shifts.length, 20);
    expect(stopwatch.elapsedMilliseconds, lessThan(3000));
  });
}
