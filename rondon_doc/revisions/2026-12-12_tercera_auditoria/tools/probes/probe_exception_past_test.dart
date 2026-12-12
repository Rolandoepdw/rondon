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
    repository = ScheduleExceptionRepositoryImpl(
      appDatabase: appDatabase,
      now: () => DateTime(2026, 12, 12, 12),
    );
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertShift(db, 'past-a', '2026-12-02', 'tpl-1');
    await insertAssignment(db, 'a-past-a', 'past-a', 'n1');
    await insertShift(db, 'past-b', '2026-12-03', 'tpl-1');
    await insertAssignment(db, 'a-past-b', 'past-b', 'n1');
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('PROBE: addException still accepts a past date', () async {
    final pastA = DateTime(2026, 12, 2);
    final pastB = DateTime(2026, 12, 3);

    final preview = await repository.previewCleanup(date: pastA);
    final previewValue = preview.getOrElse(() => throw StateError('x'));
    print(
      'PAST preview.canApply=${previewValue.canApply} '
      'reason=${previewValue.blockedReason}',
    );

    final added = await repository.addException(
      ScheduleExceptionEntity(
        id: const Uuid().v4(),
        date: pastA,
        reason: 'Alta directa en el pasado',
        createdAt: DateTime(2026, 12, 12),
      ),
    );
    print(
      'PAST addException right=${added.isRight()} '
      'value=${added.fold((f) => 'LEFT:${f.message}', (_) => 'RIGHT')}',
    );

    final created = await repository.createExceptionWithCleanup(
      ScheduleExceptionEntity(
        id: const Uuid().v4(),
        date: pastB,
        reason: 'Alta con limpieza en el pasado',
        createdAt: DateTime(2026, 12, 12),
      ),
    );
    print(
      'PAST createExceptionWithCleanup right=${created.isRight()} '
      'value=${created.fold((f) => 'LEFT:${f.message}', (v) => 'RIGHT:$v')}',
    );

    final exceptions = await db.query(
      'schedule_exceptions',
      columns: ['date', 'reason'],
      orderBy: 'date ASC',
    );
    final shifts = await db.query(
      'scheduled_shifts',
      columns: ['id', 'date'],
      orderBy: 'date ASC',
    );
    print('PAST exceptions=$exceptions');
    print('PAST shifts=$shifts');
    print(
      'PAST bypassed=${exceptions.any((row) => row['date'] == '2026-12-02')} '
      'cleanupBlocked=${created.isLeft()}',
    );
  });
}
