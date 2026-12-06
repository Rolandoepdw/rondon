import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/data/repositories/neighbor_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/schedule_exception_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/assignment_change.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_change_log_entry.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_exception.dart';

import '../support/db_harness.dart';
import '../support/shift_fixtures.dart';

void main() {
  setUpAll(DbHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late ShiftRepositoryImpl shifts;
  late NeighborRepositoryImpl neighbors;
  late ScheduleExceptionRepositoryImpl exceptions;
  late DateTime fakeNow;

  setUp(() async {
    await DbHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    fakeNow = DateTime(2026, 11, 15);
    shifts = ShiftRepositoryImpl(appDatabase: appDatabase, now: () => fakeNow);
    neighbors = NeighborRepositoryImpl(
      appDatabase: appDatabase,
      now: () => fakeNow,
    );
    exceptions = ScheduleExceptionRepositoryImpl(
      appDatabase: appDatabase,
      now: () => fakeNow,
    );
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('deleting a shift keeps its history with a snapshot', () async {
    await insertTemplate(db, 'tpl-1', quota: 2);
    await insertNeighbor(db, 'n1', name: 'Neighbor One');
    await insertShift(db, 's1', '2026-11-20', 'tpl-1');

    final added = await shifts.changeAssignment(
      const AssignmentChangeRequest.add(shiftId: 's1', neighborId: 'n1'),
    );
    expect(added.isRight(), true);
    expect(added.getOrElse(() => throw StateError('failure')).applied, true);

    expect((await shifts.deleteShift('s1')).isRight(), true);

    final log = await db.query('schedule_change_log', orderBy: 'rowid ASC');
    expect(log.length, 2);
    expect(log.every((row) => row['shift_id'] == null), true);
    expect(log.every((row) => row['shift_date'] == '2026-11-20'), true);
    expect(
      log.every((row) => row['shift_template_name'] == 'Turno tpl-1'),
      true,
    );
    expect(log.last['action'], 'DELETE_SHIFT');

    final history = await shifts.getChangeLog();
    expect(history.isRight(), true);
    final entries = history.getOrElse(() => const []);
    expect(
      entries.any((entry) => entry.action == ChangeLogAction.deleteShift),
      true,
    );
    final byShift = await shifts.getChangeLog(shiftId: 's1');
    expect(byShift.getOrElse(() => const []).length, 2);
  });

  test(
    'deactivation removes future pending assignments and keeps history',
    () async {
      await insertTemplate(db, 'tpl-1', quota: 2);
      await insertNeighbor(db, 'n1', name: 'Neighbor One');
      await insertShift(db, 'future', '2026-11-20', 'tpl-1');
      await insertAssignment(db, 'a-future', 'future', 'n1');
      await insertShift(db, 'past', '2026-11-10', 'tpl-1', status: 'AUDITADO');
      await insertAssignment(db, 'a-past', 'past', 'n1', status: 'PRESENTE');

      expect(
        (await neighbors.countFutureAssignments('n1')).getOrElse(() => 0),
        1,
      );
      expect((await neighbors.setNeighborActive('n1', false)).isRight(), true);

      expect(await assignedNeighborIds(db, 'future'), isEmpty);
      final future = await db.query(
        'scheduled_shifts',
        where: 'id = ?',
        whereArgs: ['future'],
      );
      expect(future.single['status'], 'DEFICIT_OPERATIVO');
      expect(await assignedNeighborIds(db, 'past'), ['n1']);

      final inactive = await db.query(
        'neighbors',
        columns: ['is_active'],
        where: 'id = ?',
        whereArgs: ['n1'],
      );
      expect(inactive.single['is_active'], 0);

      final log = await db.query(
        'schedule_change_log',
        where: 'action = ?',
        whereArgs: ['REMOVE'],
      );
      expect(log.single['reason'], 'Baja del vecino');
      expect(log.single['shift_date'], '2026-11-20');
    },
  );

  test('change log page reports the total and paginates', () async {
    await db.transaction((txn) async {
      for (var index = 0; index < 150; index++) {
        await txn.insert('schedule_change_log', {
          'id': 'log-$index',
          'action': 'ADD',
          'shift_id': null,
          'shift_snapshot_id': 'deleted-$index',
          'shift_date': '2026-11-20',
          'shift_template_name': 'Turno',
          'created_at': '2026-11-20 10:00:00',
        });
      }
    });

    final first = await shifts.getChangeLogPage(limit: 100);
    final firstPage = first.getOrElse(() => throw StateError('page failed'));
    expect(firstPage.total, 150);
    expect(firstPage.entries.length, 100);

    final second = await shifts.getChangeLogPage(limit: 100, offset: 100);
    final secondPage = second.getOrElse(() => throw StateError('page failed'));
    expect(secondPage.total, 150);
    expect(secondPage.entries.length, 50);
  });

  test('shift keeps the template display order snapshot', () async {
    await insertTemplate(db, 'tpl-1');
    await insertShift(db, 's-order', '2026-11-20', 'tpl-1');
    await db.update(
      'scheduled_shifts',
      {
        'template_name': 'Turno tpl-1',
        'start_time': '20:00',
        'end_time': '00:00',
        'target_quota': 1,
        'min_active_profiles': 1,
        'allowed_gender': 'MIXED',
        'display_order': 7,
      },
      where: 'id = ?',
      whereArgs: ['s-order'],
    );

    final shift = (await shifts.getShiftById('s-order'))
        .getOrElse(() => throw StateError('failure'))!;
    expect(shift.template!.displayOrder, 7);
  });

  test(
    'deactivation is blocked when a future attendance is already decided',
    () async {
      await insertTemplate(db, 'tpl-1');
      await insertNeighbor(db, 'n1', name: 'Neighbor One');
      await insertShift(db, 'future', '2026-11-20', 'tpl-1');
      await insertAssignment(
        db,
        'a-future',
        'future',
        'n1',
        status: 'PRESENTE',
      );

      final result = await neighbors.setNeighborActive('n1', false);
      expect(result.isLeft(), true);
      expect(await assignedNeighborIds(db, 'future'), ['n1']);
      final neighbor = await db.query(
        'neighbors',
        columns: ['is_active'],
        where: 'id = ?',
        whereArgs: ['n1'],
      );
      expect(neighbor.single['is_active'], 1);
    },
  );

  test('deactivation is blocked by a partial audited shift', () async {
    await insertTemplate(db, 'tpl-1');
    await insertNeighbor(db, 'n1', name: 'Neighbor One');
    await insertShift(db, 'audited', '2026-11-20', 'tpl-1', status: 'AUDITADO');
    await insertAssignment(db, 'a-audited', 'audited', 'n1');

    final result = await neighbors.setNeighborActive('n1', false);
    expect(result.isLeft(), true);
    expect(await assignedNeighborIds(db, 'audited'), ['n1']);
  });

  test('global and template-specific exceptions cannot overlap', () async {
    final global = await exceptions.addException(
      ScheduleExceptionEntity(
        id: 'global',
        date: DateTime(2026, 11, 20),
        reason: 'Global',
        createdAt: fakeNow,
      ),
    );
    expect(global.isRight(), true);

    final specific = await exceptions.addException(
      ScheduleExceptionEntity(
        id: 'specific',
        date: DateTime(2026, 11, 20),
        shiftTemplateId: 'tpl-1',
        reason: 'Specific',
        createdAt: fakeNow,
      ),
    );
    expect(specific.isLeft(), true);
  });

  test(
    'exception cleanup deletes safe shifts and blocks audited ones',
    () async {
      await insertTemplate(db, 'tpl-1');
      await insertNeighbor(db, 'n1', name: 'Neighbor One');
      await insertShift(db, 'safe', '2026-11-20', 'tpl-1');
      await insertAssignment(db, 'a-safe', 'safe', 'n1');

      final preview = await exceptions.previewCleanup(
        date: DateTime(2026, 11, 20),
      );
      final safePreview = preview.getOrElse(
        () => throw StateError('preview failed'),
      );
      expect(safePreview.canApply, true);
      expect(safePreview.safeCount, 1);

      final created = await exceptions.createExceptionWithCleanup(
        ScheduleExceptionEntity(
          id: 'exc-1',
          date: DateTime(2026, 11, 20),
          reason: 'Fiesta',
          createdAt: fakeNow,
        ),
      );
      expect(created.getOrElse(() => -1), 1);
      expect(
        await db.query(
          'scheduled_shifts',
          where: 'id = ?',
          whereArgs: ['safe'],
        ),
        isEmpty,
      );
      final deleteLog = await db.query(
        'schedule_change_log',
        where: 'action = ?',
        whereArgs: ['DELETE_SHIFT'],
      );
      expect(deleteLog.single['shift_date'], '2026-11-20');

      await insertShift(
        db,
        'audited',
        '2026-11-21',
        'tpl-1',
        status: 'AUDITADO',
      );
      final blocked = await exceptions.previewCleanup(
        date: DateTime(2026, 11, 21),
      );
      expect(
        blocked.getOrElse(() => throw StateError('preview failed')).canApply,
        false,
      );
      final blockedCreate = await exceptions.createExceptionWithCleanup(
        ScheduleExceptionEntity(
          id: 'exc-2',
          date: DateTime(2026, 11, 21),
          reason: 'No se puede',
          createdAt: fakeNow,
        ),
      );
      expect(blockedCreate.isLeft(), true);
      expect(
        await db.query(
          'scheduled_shifts',
          where: 'id = ?',
          whereArgs: ['audited'],
        ),
        isNotEmpty,
      );
      expect(
        await db.query(
          'schedule_exceptions',
          where: 'id = ?',
          whereArgs: ['exc-2'],
        ),
        isEmpty,
      );
    },
  );
}
