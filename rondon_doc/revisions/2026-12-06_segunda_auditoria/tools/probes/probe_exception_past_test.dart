// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/data/repositories/schedule_exception_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_exception.dart';

import '_audit_support.dart';

void main() {
  setUpAll(AuditHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late ScheduleExceptionRepositoryImpl repository;

  setUp(() async {
    await AuditHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    repository = ScheduleExceptionRepositoryImpl(appDatabase: appDatabase);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('PROBE: an exception can erase a past, unaudited shift', () async {
    final today = DateTime.now();
    final past = DateTime(today.year, today.month, today.day - 10);
    final future = DateTime(today.year, today.month, today.day + 10);

    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertShift(db, 'past-shift', dateString(past), 'tpl-1');
    await insertAssignment(db, 'a-past', 'past-shift', 'n1');
    await insertShift(db, 'future-shift', dateString(future), 'tpl-1');
    await insertAssignment(db, 'a-future', 'future-shift', 'n1');

    final pastPreview = await repository.previewCleanup(date: past);
    final futurePreview = await repository.previewCleanup(date: future);
    print(
      'PREVIEW past.canApply=${pastPreview.getOrElse(() => throw StateError('x')).canApply} '
      'past.safe=${pastPreview.getOrElse(() => throw StateError('x')).safeCount}',
    );
    print(
      'PREVIEW future.canApply=${futurePreview.getOrElse(() => throw StateError('x')).canApply} '
      'future.safe=${futurePreview.getOrElse(() => throw StateError('x')).safeCount}',
    );

    final created = await repository.createExceptionWithCleanup(
      ScheduleExceptionEntity(
        id: const Uuid().v4(),
        date: past,
        reason: 'Fiesta pasada',
        createdAt: DateTime.now(),
      ),
    );
    print('CREATE past right=${created.isRight()} value=${created.fold((f) => 'LEFT:${f.message}', (v) => v)}');

    final remaining = await db.query('scheduled_shifts', orderBy: 'id ASC');
    print('REMAINING shifts=${remaining.map((row) => row['id']).toList()}');
    final log = await db.query(
      'schedule_change_log',
      where: 'action = ?',
      whereArgs: ['DELETE_SHIFT'],
    );
    print('DELETE-LOG rows=${log.length} dates=${log.map((row) => row['shift_date']).toList()}');
  });
}
