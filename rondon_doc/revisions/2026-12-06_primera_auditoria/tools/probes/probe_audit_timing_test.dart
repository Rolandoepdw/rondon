// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';

import '_review_support.dart';

void main() {
  setUpAll(ReviewHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late ShiftRepositoryImpl repository;

  setUp(() async {
    await ReviewHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    repository = ShiftRepositoryImpl(appDatabase: appDatabase);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('PROBE: tonight shift can be audited before it starts', () async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayStr =
        '${today.year.toString().padLeft(4, '0')}-'
        '${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';

    await insertTemplate(db, 'tpl-night', quota: 1);
    await db.update(
      'shift_templates',
      {'start_time': '23:59', 'end_time': '04:00'},
      where: 'id = ?',
      whereArgs: ['tpl-night'],
    );
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertShift(db, 'shift-tonight', todayStr, 'tpl-night');
    await insertAssignment(db, 'a1', 'shift-tonight', 'n1');

    final audit = await repository.auditShiftAttendance(
      shiftId: 'shift-tonight',
      attendanceMap: {'n1': AttendanceStatus.falta},
    );
    final balance = (await db.query(
      'neighbors',
      where: 'id = ?',
      whereArgs: ['n1'],
    )).single['balance'];
    print('EARLY-AUDIT now=${now.toIso8601String()} right=${audit.isRight()} balance=$balance');
  });

  test('PROBE: copyWith clears replacementShiftId when starting a load', () {
    const state = ShiftsState();
    final next = state.copyWith(
      clearCandidates: true,
      replacementShiftId: 'shift-123',
    );
    print('REPLACEMENT-ID requested=shift-123 actual=${next.replacementShiftId}');
  });
}
