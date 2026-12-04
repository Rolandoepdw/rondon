import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/error/failures.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';

import '../support/db_harness.dart';

void main() {
  setUpAll(DbHarness.initFfi);

  late AppDatabase appDatabase;
  late ShiftRepositoryImpl repository;
  late DateTime fakeNow;

  setUp(() async {
    await DbHarness.reset();
    appDatabase = AppDatabase.instance;
    fakeNow = DateTime(2026, 11, 1);
    repository = ShiftRepositoryImpl(
      appDatabase: appDatabase,
      now: () => fakeNow,
    );
    await _seedScenario();
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test(
    'a substitute covers the shift, earns a point and cannot be paid twice',
    () async {
      final db = await appDatabase.database;

      final result = await repository.executeSubstitution(
        shiftId: 'shift-1',
        originalNeighborId: 'original',
        substituteNeighborId: 'substitute',
        effectiveProfile: OperationalProfile.support,
      );
      expect(result.isRight(), true);

      var shift = (await repository.getShiftById('shift-1'))
          .getOrElse(() => null)!;
      expect(shift.status, ShiftStatus.replanificado);
      expect(shift.currentCount, 1);
      expect(shift.effectiveAssignments.single.neighborId, 'substitute');
      expect(
        shift.effectiveAssignments.single.effectiveOperationalProfile,
        OperationalProfile.active,
      );

      expect(await _balance(db, 'original'), -1);
      expect(await _balance(db, 'substitute'), 0);

      fakeNow = DateTime(2026, 11, 11, 5);
      final auditResult = await repository.auditShiftAttendance(
        shiftId: 'shift-1',
        attendanceMap: {
          'original': AttendanceStatus.falta,
          'substitute': AttendanceStatus.presente,
        },
        notes: 'Cubierto',
      );
      expect(auditResult.isRight(), true);

      shift = (await repository.getShiftById('shift-1')).getOrElse(() => null)!;
      expect(shift.status, ShiftStatus.auditado);
      expect(await _balance(db, 'substitute'), 1);

      // Running the same terminal action again must not mint another point.
      await repository.auditShiftAttendance(
        shiftId: 'shift-1',
        attendanceMap: {'substitute': AttendanceStatus.presente},
      );
      expect(await _balance(db, 'substitute'), 1);

      final lateSubstitution = await repository.executeSubstitution(
        shiftId: 'shift-1',
        originalNeighborId: 'original',
        substituteNeighborId: 'third',
        effectiveProfile: OperationalProfile.active,
      );
      expect(lateSubstitution.isLeft(), true);
    },
  );

  test('rejects a substitute inside the rest window', () async {
    final db = await appDatabase.database;
    await db.insert('scheduled_shifts', {
      'id': 'shift-rest',
      'date': '2026-11-09',
      'shift_template_id': 'template-1',
      'status': 'PLANIFICADO',
    });
    await db.insert('shift_assignments', {
      'id': 'assignment-rest',
      'scheduled_shift_id': 'shift-rest',
      'neighbor_id': 'substitute',
      'is_substitute': 0,
      'attendance_status': 'PENDIENTE',
      'effective_operational_profile': 'ACTIVE',
      'balance_impacted': 0,
    });

    final result = await repository.executeSubstitution(
      shiftId: 'shift-1',
      originalNeighborId: 'original',
      substituteNeighborId: 'substitute',
      effectiveProfile: OperationalProfile.active,
    );

    expect(result.isLeft(), true);
    expect(
      result.fold(
        (failure) => failure is RestPeriodViolationFailure,
        (_) => false,
      ),
      true,
    );
    expect(await _balance(db, 'original'), 0);
    expect(await _balance(db, 'substitute'), 0);
  });

  test('rejects a substitution that breaks the active minimum', () async {
    final db = await appDatabase.database;
    await db.update(
      'shift_templates',
      {'target_quota': 3, 'min_active_profiles': 2},
      where: 'id = ?',
      whereArgs: ['template-1'],
    );
    await db.update(
      'neighbors',
      {'operational_profile': 'SUPPORT'},
      where: 'id = ?',
      whereArgs: ['substitute'],
    );
    await db.insert('shift_assignments', {
      'id': 'assignment-third',
      'scheduled_shift_id': 'shift-1',
      'neighbor_id': 'third',
      'is_substitute': 0,
      'attendance_status': 'PENDIENTE',
      'effective_operational_profile': 'ACTIVE',
      'balance_impacted': 0,
    });
    await db.update(
      'app_settings',
      {'value': '0'},
      where: 'key = ?',
      whereArgs: ['allow_under_quota'],
    );

    final result = await repository.executeSubstitution(
      shiftId: 'shift-1',
      originalNeighborId: 'original',
      substituteNeighborId: 'substitute',
      effectiveProfile: OperationalProfile.support,
    );

    expect(result.isLeft(), true);
    expect(
      result.fold(
        (failure) => failure is UnderQuotaNotAllowedFailure,
        (_) => false,
      ),
      true,
    );
    expect(await _balance(db, 'original'), 0);
  });

  test('rejects substituting a substitute', () async {
    final db = await appDatabase.database;
    await db.update(
      'shift_assignments',
      {'is_substitute': 1, 'substitute_for_neighbor_id': 'third'},
      where: 'scheduled_shift_id = ? AND neighbor_id = ?',
      whereArgs: ['shift-1', 'original'],
    );

    final result = await repository.executeSubstitution(
      shiftId: 'shift-1',
      originalNeighborId: 'original',
      substituteNeighborId: 'substitute',
      effectiveProfile: OperationalProfile.active,
    );

    expect(result.isLeft(), true);
  });

  test('leaving a shift uncovered respects the under-quota setting', () async {
    final db = await appDatabase.database;

    final allowed = await repository.executeSubstitution(
      shiftId: 'shift-2',
      originalNeighborId: 'original',
      substituteNeighborId: null,
      effectiveProfile: OperationalProfile.active,
    );
    expect(allowed.isRight(), true);

    final shift = (await repository.getShiftById('shift-2'))
        .getOrElse(() => null)!;
    expect(shift.status, ShiftStatus.deficitOperativo);
    expect(shift.currentCount, 0);
    expect(await _balance(db, 'original'), -1);

    await db.update(
      'app_settings',
      {'value': '0'},
      where: 'key = ?',
      whereArgs: ['allow_under_quota'],
    );

    final blocked = await repository.executeSubstitution(
      shiftId: 'shift-3',
      originalNeighborId: 'third',
      substituteNeighborId: null,
      effectiveProfile: OperationalProfile.active,
    );
    expect(blocked.isLeft(), true);
    expect(
      blocked.fold(
        (failure) => failure is UnderQuotaNotAllowedFailure,
        (_) => false,
      ),
      true,
    );
    expect(await _balance(db, 'third'), 0);
  });
}

Future<void> _seedScenario() async {
  final db = await AppDatabase.instance.database;

  await db.insert('shift_templates', {
    'id': 'template-1',
    'name': 'Turno de prueba',
    'start_time': '22:00',
    'end_time': '02:00',
    'allowed_gender': 'MIXED',
    'target_quota': 1,
    'min_active_profiles': 1,
    'display_order': 1,
    'is_active': 1,
  });

  for (final neighbor in [
    ('original', 'Original', 'MALE', 'ACTIVE'),
    ('substitute', 'Sustituta', 'FEMALE', 'ACTIVE'),
    ('third', 'Tercero', 'MALE', 'ACTIVE'),
  ]) {
    await db.insert('neighbors', {
      'id': neighbor.$1,
      'full_name': neighbor.$2,
      'gender': neighbor.$3,
      'operational_profile': neighbor.$4,
      'balance': 0,
      'is_active': 1,
    });
  }

  for (final shift in [
    ('shift-1', '2026-11-10', 'original'),
    ('shift-2', '2026-11-11', 'original'),
    ('shift-3', '2026-11-12', 'third'),
  ]) {
    await db.insert('scheduled_shifts', {
      'id': shift.$1,
      'date': shift.$2,
      'shift_template_id': 'template-1',
      'status': 'PLANIFICADO',
    });
    await db.insert('shift_assignments', {
      'id': 'assignment-${shift.$1}',
      'scheduled_shift_id': shift.$1,
      'neighbor_id': shift.$3,
      'is_substitute': 0,
      'attendance_status': 'PENDIENTE',
      'effective_operational_profile': 'ACTIVE',
      'balance_impacted': 0,
    });
  }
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
