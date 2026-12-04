// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/data/repositories/neighbor_repository_impl.dart';
import 'package:rondon/features/neighbors/domain/entities/base_squad.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/assignment_change.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/shifts/domain/services/schedule_planner.dart';

import '_review_support.dart';

void main() {
  setUpAll(ReviewHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late ShiftRepositoryImpl repository;
  late NeighborRepositoryImpl neighborRepository;

  setUp(() async {
    await ReviewHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    repository = ShiftRepositoryImpl(appDatabase: appDatabase);
    neighborRepository = NeighborRepositoryImpl(appDatabase: appDatabase);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('PROBE: same-day conflict can be hidden behind a soft rest warning', () async {
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertTemplate(db, 'tpl-2', quota: 1);
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertNeighbor(db, 'n2', name: 'N2');

    await insertShift(db, 'source', '2026-11-10', 'tpl-1');
    await insertShift(db, 'target', '2026-11-15', 'tpl-1');
    await insertShift(db, 'near', '2026-11-14', 'tpl-1');
    await insertShift(db, 'same-day', '2026-11-15', 'tpl-2');

    await insertAssignment(db, 'a-source', 'source', 'n1');
    await insertAssignment(db, 'a-near', 'near', 'n1');
    await insertAssignment(db, 'a-same', 'same-day', 'n1');
    await insertAssignment(db, 'a-other', 'source', 'n2');

    final evaluation = await repository.evaluateAssignmentChange(
      const AssignmentChangeRequest.move(
        shiftId: 'source',
        neighborId: 'n1',
        targetShiftId: 'target',
      ),
    );
    final evaluated = evaluation.getOrElse(() => throw StateError('x'));
    print('HIDDEN-SAMEDAY codes=${evaluated.violations.map((v) => '${v.code}:hard=${v.isHard}').toList()}');

    final applied = await repository.changeAssignment(
      const AssignmentChangeRequest.move(
        shiftId: 'source',
        neighborId: 'n1',
        targetShiftId: 'target',
        allowOverride: true,
        reason: 'prueba',
      ),
    );
    print('HIDDEN-SAMEDAY applied=${applied.getOrElse(() => throw StateError('x')).applied}');
    final rows = await db.query(
      'shift_assignments',
      where: 'neighbor_id = ? AND scheduled_shift_id IN (?, ?)',
      whereArgs: ['n1', 'target', 'same-day'],
    );
    print('HIDDEN-SAMEDAY assignments=${rows.map((r) => r['scheduled_shift_id']).toList()}');
  });

  test('PROBE: changing a penalized absence to present does not return the point', () async {
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'Original');
    await insertNeighbor(db, 'n2', name: 'Substitute');
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');

    final substitution = await repository.executeSubstitution(
      shiftId: 'shift-a',
      originalNeighborId: 'n1',
      substituteNeighborId: 'n2',
      effectiveProfile: OperationalProfile.active,
    );
    print('AUDIT-REVERSAL substitutionRight=${substitution.isRight()}');
    final afterSub = (await neighborRepository.getNeighborById('n1')).getOrElse(() => throw StateError('x'))!;
    print('AUDIT-REVERSAL afterSubstitution=${afterSub.balance}');

    final audit = await repository.auditShiftAttendance(
      shiftId: 'shift-a',
      attendanceMap: {
        'n1': AttendanceStatus.presente,
        'n2': AttendanceStatus.presente,
      },
    );
    print('AUDIT-REVERSAL auditRight=${audit.isRight()}');
    final afterAudit = (await neighborRepository.getNeighborById('n1')).getOrElse(() => throw StateError('x'))!;
    print('AUDIT-REVERSAL afterAudit=${afterAudit.balance} attendance=${(await repository.getShiftById('shift-a')).getOrElse(() => throw StateError('x'))!.assignments.map((a) => '${a.neighborId}:${a.attendanceStatus}').toList()}');
  });

  test('PROBE: a substitute can be substituted and penalized', () async {
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'Original');
    await insertNeighbor(db, 'n2', name: 'Substitute');
    await insertNeighbor(db, 'n3', name: 'Second substitute');
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');

    await repository.executeSubstitution(
      shiftId: 'shift-a',
      originalNeighborId: 'n1',
      substituteNeighborId: 'n2',
      effectiveProfile: OperationalProfile.active,
    );

    final second = await repository.executeSubstitution(
      shiftId: 'shift-a',
      originalNeighborId: 'n2',
      substituteNeighborId: 'n3',
      effectiveProfile: OperationalProfile.active,
    );
    final n2 = (await neighborRepository.getNeighborById('n2')).getOrElse(() => throw StateError('x'))!;
    print('SUB-OF-SUB secondRight=${second.isRight()} n2Balance=${n2.balance}');
  });

  test('PROBE: removing someone from a past shift avoids the ledger penalty', () async {
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'N1');
    final now = DateTime.now();
    final past = DateTime(now.year, now.month, now.day - 5);
    final pastStr =
        '${past.year.toString().padLeft(4, '0')}-'
        '${past.month.toString().padLeft(2, '0')}-'
        '${past.day.toString().padLeft(2, '0')}';
    await insertShift(db, 'past', pastStr, 'tpl-1');
    await insertAssignment(db, 'a1', 'past', 'n1');

    final result = await repository.changeAssignment(
      AssignmentChangeRequest.remove(
        shiftId: 'past',
        neighborId: 'n1',
        allowOverride: true,
        reason: 'corrección',
      ),
    );
    final ledger = await db.query('balance_ledger_records');
    final shift = (await repository.getShiftById('past')).getOrElse(() => throw StateError('x'))!;
    print('PAST-REMOVE applied=${result.getOrElse(() => throw StateError('x')).applied} ledger=${ledger.length} status=${shift.status}');
  });

  test('PROBE: swapping an inactive neighbor is not flagged', () async {
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertTemplate(db, 'tpl-2', quota: 1);
    await insertNeighbor(db, 'n1', name: 'Active');
    await insertNeighbor(db, 'n2', name: 'Inactive', active: false);
    await insertShift(db, 'source', '2026-11-10', 'tpl-1');
    await insertShift(db, 'target', '2026-11-15', 'tpl-2');
    await insertAssignment(db, 'a1', 'source', 'n1');
    await insertAssignment(db, 'a2', 'target', 'n2');

    final evaluation = await repository.evaluateAssignmentChange(
      const AssignmentChangeRequest.swap(
        shiftId: 'source',
        neighborId: 'n1',
        targetShiftId: 'target',
        targetNeighborId: 'n2',
      ),
    );
    final evaluated = evaluation.getOrElse(() => throw StateError('x'));
    print('INACTIVE-SWAP codes=${evaluated.violations.map((v) => '${v.code}:hard=${v.isHard}').toList()}');
  });

  test('PROBE: planner allows overlapping overnight shifts with minDays=0', () {
    const night = ShiftTemplateEntity(
      id: 'night',
      name: 'Night',
      startTime: '22:00',
      endTime: '02:00',
      allowedGender: AllowedGenderPolicy.mixed,
      targetQuota: 1,
      minActiveProfiles: 1,
      displayOrder: 1,
      isActive: true,
    );
    const dawn = ShiftTemplateEntity(
      id: 'dawn',
      name: 'Dawn',
      startTime: '00:00',
      endTime: '04:00',
      allowedGender: AllowedGenderPolicy.mixed,
      targetQuota: 1,
      minActiveProfiles: 1,
      displayOrder: 2,
      isActive: true,
    );
    const neighbor = NeighborEntity(
      id: 'n1',
      fullName: 'N1',
      gender: Gender.male,
      operationalProfile: OperationalProfile.active,
      balance: 0,
      isActive: true,
    );

    final shifts = SchedulePlanner().plan(
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 2),
      templates: const [night, dawn],
      squads: const <BaseSquadEntity>[],
      neighbors: const [neighbor],
      minDaysBetweenShifts: 0,
      existingShiftKeys: const {'2026-11-01|dawn', '2026-11-02|night'},
      existingWorkDates: const {},
    );
    print('OVERLAP ${shifts.map((s) => '${s.date.toIso8601String().substring(0, 10)}:${s.shiftTemplateId}:${s.assignments.map((a) => a.neighborId).toList()}').toList()}');
  });
}
