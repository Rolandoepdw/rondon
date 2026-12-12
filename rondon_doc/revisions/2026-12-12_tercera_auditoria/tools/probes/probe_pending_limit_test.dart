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
    repository = ShiftRepositoryImpl(
      appDatabase: appDatabase,
      now: () => DateTime(2026, 12, 12, 12),
    );
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'N1');
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('PROBE: the "all pending" page is capped at 200 with no offset', () async {
    final start = DateTime(2025, 1, 1);
    for (var day = 0; day < 260; day++) {
      final date = DateTime(start.year, start.month, start.day + day);
      final shiftId = 's-$day';
      await insertShift(db, shiftId, dateString(date), 'tpl-1');
      await insertAssignment(db, 'a-$day', shiftId, 'n1');
    }

    final page = await repository.getPendingAudits(limit: 200);
    final value = page.getOrElse(() => throw StateError('x'));
    final rest = await repository.getPendingAudits(limit: 200, offset: 200);
    final restValue = rest.getOrElse(() => throw StateError('x'));
    print(
      'PENDING total=${value.total} returned=${value.shifts.length} '
      'first=${value.shifts.first.date} last=${value.shifts.last.date}',
    );
    print(
      'PENDING nextOffset returned=${restValue.shifts.length} '
      'first=${restValue.shifts.isEmpty ? '-' : restValue.shifts.first.date} '
      'last=${restValue.shifts.isEmpty ? '-' : restValue.shifts.last.date}',
    );
  });
}
