import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/neighbors/data/repositories/neighbor_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/schedule_exception_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/assignment_change.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_exception.dart';

import '../support/db_harness.dart';
import '../support/shift_fixtures.dart';

void main() {
  setUpAll(DbHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late DateTime fakeNow;
  late ShiftRepositoryImpl shifts;
  late NeighborRepositoryImpl neighbors;
  late ScheduleExceptionRepositoryImpl exceptions;

  setUp(() async {
    await DbHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    fakeNow = DateTime(2026, 11, 15, 10);
    shifts = ShiftRepositoryImpl(appDatabase: appDatabase, now: () => fakeNow);
    neighbors = NeighborRepositoryImpl(
      appDatabase: appDatabase,
      now: () => fakeNow,
    );
    exceptions = ScheduleExceptionRepositoryImpl(
      appDatabase: appDatabase,
      now: () => fakeNow,
    );

    await insertTemplate(
      db,
      'tpl-1',
      quota: 2,
      startTime: '00:00',
      endTime: '04:00',
    );
    await insertNeighbor(db, 'n1', name: 'Neighbor One');
    await insertShift(db, 'ended', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a-ended', 'ended', 'n1');
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('an ended shift cannot be replanned, substituted or deleted', () async {
    final substitution = await shifts.executeSubstitution(
      shiftId: 'ended',
      originalNeighborId: 'n1',
      substituteNeighborId: null,
      effectiveProfile: OperationalProfile.active,
    );
    expect(substitution.isLeft(), true);

    final remove = await shifts.changeAssignment(
      const AssignmentChangeRequest.remove(shiftId: 'ended', neighborId: 'n1'),
    );
    expect(remove.getOrElse(() => throw StateError('failure')).applied, false);
    expect(
      remove
          .getOrElse(() => throw StateError('failure'))
          .evaluation
          .hardViolations
          .any(
            (violation) => violation.code == RuleViolationCode.pastShiftLocked,
          ),
      true,
    );

    expect((await shifts.deleteShift('ended')).isLeft(), true);
    expect(await assignedNeighborIds(db, 'ended'), ['n1']);
  });

  test(
    'deactivation is blocked when the neighbor has an ended un-audited shift',
    () async {
      final result = await neighbors.setNeighborActive('n1', false);

      expect(result.isLeft(), true);
      expect(await assignedNeighborIds(db, 'ended'), ['n1']);
      final active = await db.query(
        'neighbors',
        columns: ['is_active'],
        where: 'id = ?',
        whereArgs: ['n1'],
      );
      expect(active.single['is_active'], 1);
    },
  );

  test('exceptions only accept future dates', () async {
    final today = await exceptions.previewCleanup(date: DateTime(2026, 11, 15));
    expect(today.getOrElse(() => throw StateError('failure')).canApply, false);
    final yesterday = await exceptions.previewCleanup(
      date: DateTime(2026, 11, 14),
    );
    expect(
      yesterday.getOrElse(() => throw StateError('failure')).canApply,
      false,
    );
    final tomorrow = await exceptions.previewCleanup(
      date: DateTime(2026, 11, 16),
    );
    expect(
      tomorrow.getOrElse(() => throw StateError('failure')).canApply,
      true,
    );
  });

  test(
    'addException and cleanup reject past dates without leaving data',
    () async {
      final todayAdd = await exceptions.addException(
        ScheduleExceptionEntity(
          id: 'exc-today',
          date: DateTime(2026, 11, 15),
          reason: 'Hoy',
          createdAt: fakeNow,
        ),
      );
      expect(todayAdd.isLeft(), true);
      final yesterdayAdd = await exceptions.addException(
        ScheduleExceptionEntity(
          id: 'exc-yesterday',
          date: DateTime(2026, 11, 14),
          reason: 'Ayer',
          createdAt: fakeNow,
        ),
      );
      expect(yesterdayAdd.isLeft(), true);

      final cleanup = await exceptions.createExceptionWithCleanup(
        ScheduleExceptionEntity(
          id: 'exc-cleanup-today',
          date: DateTime(2026, 11, 15),
          reason: 'Hoy con limpieza',
          createdAt: fakeNow,
        ),
      );
      expect(cleanup.isLeft(), true);

      final futureAdd = await exceptions.addException(
        ScheduleExceptionEntity(
          id: 'exc-future',
          date: DateTime(2026, 11, 16),
          reason: 'Mañana',
          createdAt: fakeNow,
        ),
      );
      expect(futureAdd.isRight(), true);

      final rows = await db.query(
        'schedule_exceptions',
        columns: ['id', 'date'],
        orderBy: 'id ASC',
      );
      expect(rows.length, 1);
      expect(rows.single['id'], 'exc-future');
      expect(rows.single['date'], '2026-11-16');
      expect(await assignedNeighborIds(db, 'ended'), ['n1']);
    },
  );

  test('an in-progress shift cannot be edited', () async {
    fakeNow = DateTime(2026, 11, 15, 21);
    await insertTemplate(db, 'tpl-2');
    await insertShift(db, 'live', '2026-11-15', 'tpl-2');
    await insertAssignment(db, 'a-live', 'live', 'n1');

    final remove = await shifts.changeAssignment(
      const AssignmentChangeRequest.remove(shiftId: 'live', neighborId: 'n1'),
    );
    expect(remove.getOrElse(() => throw StateError('failure')).applied, false);
    expect((await shifts.deleteShift('live')).isLeft(), true);
  });

  test('a shift with decided attendance cannot be deleted', () async {
    await insertShift(db, 'decided', '2026-11-20', 'tpl-1');
    await insertAssignment(
      db,
      'a-decided',
      'decided',
      'n1',
      status: 'PRESENTE',
    );

    final result = await shifts.deleteShift('decided');
    expect(result.isLeft(), true);
    expect(
      await db.query(
        'scheduled_shifts',
        where: 'id = ?',
        whereArgs: ['decided'],
      ),
      isNotEmpty,
    );
  });
}
