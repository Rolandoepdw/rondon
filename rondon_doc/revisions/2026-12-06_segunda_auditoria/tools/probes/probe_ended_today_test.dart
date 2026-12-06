// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/data/repositories/neighbor_repository_impl.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/assignment_change.dart';

import '_audit_support.dart';

void main() {
  setUpAll(AuditHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late DateTime fakeNow;

  setUp(() async {
    await AuditHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    fakeNow = DateTime(2026, 11, 15, 10);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  Future<void> seedEndedShift() async {
    await insertTemplate(
      db,
      'tpl-night',
      quota: 1,
      start: '00:00',
      end: '04:00',
    );
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertNeighbor(db, 'n2', name: 'N2');
    await insertShift(db, 'shift-today', dateString(fakeNow), 'tpl-night');
    await insertAssignment(db, 'a1', 'shift-today', 'n1');
  }

  test('PROBE: deactivation removes an already-ended shift from today', () async {
    await seedEndedShift();
    final repository = NeighborRepositoryImpl(
      appDatabase: appDatabase,
      now: () => fakeNow,
    );

    final count = await repository.countFutureAssignments('n1');
    print('DEACT count=${count.getOrElse(() => -1)}');
    final result = await repository.setNeighborActive('n1', false);
    print('DEACT right=${result.isRight()}');
    print('DEACT remaining=${await assignedNeighborIds(db, 'shift-today')}');
    final neighbor = await db.query(
      'neighbors',
      columns: ['is_active'],
      where: 'id = ?',
      whereArgs: ['n1'],
    );
    print('DEACT active=${neighbor.single['is_active']}');
  });

  test('PROBE: manual remove is allowed on an already-ended shift today', () async {
    await seedEndedShift();
    final repository = ShiftRepositoryImpl(
      appDatabase: appDatabase,
      now: () => fakeNow,
    );

    final result = await repository.changeAssignment(
      const AssignmentChangeRequest.remove(
        shiftId: 'shift-today',
        neighborId: 'n1',
        allowOverride: true,
        reason: 'prueba',
      ),
    );
    final value = result.getOrElse(() => throw StateError('x'));
    print(
      'ENDED-REMOVE right=${result.isRight()} applied=${value.applied} '
      'codes=${value.evaluation.violations.map((v) => v.code).toList()}',
    );
    print('ENDED-REMOVE remaining=${await assignedNeighborIds(db, 'shift-today')}');
  });

  test('PROBE: substitution is allowed on an already-ended shift today', () async {
    await seedEndedShift();
    final repository = ShiftRepositoryImpl(
      appDatabase: appDatabase,
      now: () => fakeNow,
    );

    final result = await repository.executeSubstitution(
      shiftId: 'shift-today',
      originalNeighborId: 'n1',
      substituteNeighborId: 'n2',
      effectiveProfile: OperationalProfile.active,
    );
    print('ENDED-SUB right=${result.isRight()} left=${result.fold((f) => f.message, (_) => '')}');
    print('ENDED-SUB remaining=${await assignedNeighborIds(db, 'shift-today')}');
  });

  test('PROBE: deleting an already-ended shift today is allowed', () async {
    await seedEndedShift();
    final repository = ShiftRepositoryImpl(
      appDatabase: appDatabase,
      now: () => fakeNow,
    );

    final result = await repository.deleteShift('shift-today');
    print('ENDED-DELETE right=${result.isRight()} left=${result.fold((f) => f.message, (_) => '')}');
    final remaining = await db.query(
      'scheduled_shifts',
      where: 'id = ?',
      whereArgs: ['shift-today'],
    );
    print('ENDED-DELETE remaining=${remaining.length}');
  });
}
