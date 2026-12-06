// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/assignment_change.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_change_log_entry.dart';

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

  test('PROBE: change log cannot be read after a shift is deleted', () async {
    final future = DateTime.now().add(const Duration(days: 10));
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertShift(db, 'shift-a', dateString(future), 'tpl-1');

    final added = await repository.changeAssignment(
      const AssignmentChangeRequest.add(shiftId: 'shift-a', neighborId: 'n1'),
    );
    print('ADD applied=${added.getOrElse(() => throw StateError('x')).applied}');

    final deleted = await repository.deleteShift('shift-a');
    print('DELETE right=${deleted.isRight()}');

    final raw = await db.query('schedule_change_log', orderBy: 'rowid ASC');
    print(
      'RAW rows=${raw.map((row) => {'action': row['action'], 'shift_id': row['shift_id'], 'shift_date': row['shift_date']}).toList()}',
    );

    final log = await repository.getChangeLog();
    print(
      'GET-CHANGE-LOG right=${log.isRight()} '
      'entries=${log.fold((f) => 'LEFT:${f.message}', (v) => v.length)}',
    );

    final byShift = await repository.getChangeLog(shiftId: 'shift-a');
    print(
      'GET-CHANGE-LOG-BY-SHIFT right=${byShift.isRight()} '
      'entries=${byShift.fold((f) => 'LEFT:${f.message}', (v) => v.length)}',
    );
  });

  test('PROBE: ScheduleChangeLogEntry rejects a null shift_id', () {
    try {
      final entry = ScheduleChangeLogEntry.fromMap({
        'id': 'log-1',
        'action': 'DELETE_SHIFT',
        'shift_id': null,
        'neighbor_id': null,
        'target_shift_id': null,
        'target_neighbor_id': null,
        'reason': 'borrado',
        'violations': null,
        'created_at': '2026-12-06 10:00:00',
        'shift_date': '2026-11-20',
        'shift_template_name': 'Turno',
      });
      print('ENTRY parsed shiftId=${entry.shiftId}');
    } catch (error) {
      print('ENTRY error=$error');
    }
  });
}
