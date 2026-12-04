import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';

import '../support/db_harness.dart';
import '../support/shift_fixtures.dart';

void main() {
  setUpAll(DbHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late ShiftRepositoryImpl repository;
  late DateTime fakeNow;

  setUp(() async {
    await DbHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    fakeNow = DateTime(2026, 11, 11, 5);
    repository = ShiftRepositoryImpl(
      appDatabase: appDatabase,
      now: () => fakeNow,
    );

    await insertTemplate(db, 'tpl-1', quota: 2, minActive: 1);
    await insertNeighbor(db, 'n1', name: 'Neighbor One');
    await insertNeighbor(db, 'n2', name: 'Neighbor Two');
    await insertShift(db, 'shift-a', '2026-11-10', 'tpl-1');
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('partial audit is rejected and leaves the shift open', () async {
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'a2', 'shift-a', 'n2');

    final result = await repository.auditShiftAttendance(
      shiftId: 'shift-a',
      attendanceMap: {'n1': AttendanceStatus.presente},
    );

    expect(result.isLeft(), true);
    final shift = (await repository.getShiftById('shift-a'))
        .getOrElse(() => throw StateError('failure'))!;
    expect(shift.status, ShiftStatus.planificado);
    expect(
      shift.assignments
          .firstWhere((assignment) => assignment.neighborId == 'n2')
          .attendanceStatus,
      AttendanceStatus.pendiente,
    );
  });

  test('audit before the shift ends is rejected', () async {
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'a2', 'shift-a', 'n2');
    fakeNow = DateTime(2026, 11, 10, 10);

    final result = await repository.auditShiftAttendance(
      shiftId: 'shift-a',
      attendanceMap: {
        'n1': AttendanceStatus.presente,
        'n2': AttendanceStatus.presente,
      },
    );

    expect(result.isLeft(), true);
    final shift = (await repository.getShiftById('shift-a'))
        .getOrElse(() => throw StateError('failure'))!;
    expect(shift.status, ShiftStatus.planificado);
  });

  test('changing a penalized absence to present returns the point', () async {
    await insertAssignment(db, 'a1', 'shift-a', 'n1', status: 'FALTA');
    await db.insert('balance_ledger_records', {
      'id': 'ledger-absence',
      'neighbor_id': 'n1',
      'scheduled_shift_id': 'shift-a',
      'delta': -1,
      'reason': 'INASISTENCIA',
    });
    expect(await _balance(db, 'n1'), -1);

    final result = await repository.auditShiftAttendance(
      shiftId: 'shift-a',
      attendanceMap: {'n1': AttendanceStatus.presente},
    );

    expect(result.isRight(), true);
    expect(await _balance(db, 'n1'), 0);
    final shift = (await repository.getShiftById('shift-a'))
        .getOrElse(() => throw StateError('failure'))!;
    expect(shift.status, ShiftStatus.auditado);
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
