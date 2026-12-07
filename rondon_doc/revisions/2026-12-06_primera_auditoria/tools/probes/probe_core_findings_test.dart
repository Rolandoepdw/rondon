// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/data/repositories/neighbor_repository_impl.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/assignment_change.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';

import 'package:rondon/features/neighbors/domain/repositories/neighbor_repository.dart';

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

  test('PROBE: under-quota setting does not change manual removal', () async {
    await insertTemplate(db, 'tpl-1', quota: 2);
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertNeighbor(db, 'n2', name: 'N2');
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'a2', 'shift-a', 'n2');

    // allow_under_quota = 1
    final allowed = await repository.changeAssignment(
      const AssignmentChangeRequest.remove(
        shiftId: 'shift-a',
        neighborId: 'n1',
      ),
    );
    print('ALLOWED=true applied=${allowed.getOrElse(() => throw StateError('x')).applied}');

    // reset
    await db.delete('shift_assignments');
    await db.delete('scheduled_shifts');
    await db.update('app_settings', {'value': '0'}, where: 'key = ?', whereArgs: ['allow_under_quota']);
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'a2', 'shift-a', 'n2');

    final blockedSetting = await repository.changeAssignment(
      const AssignmentChangeRequest.remove(
        shiftId: 'shift-a',
        neighborId: 'n1',
      ),
    );
    print('ALLOWED=false applied=${blockedSetting.getOrElse(() => throw StateError('x')).applied}');
    print('ALLOWED=false codes=${blockedSetting.getOrElse(() => throw StateError('x')).evaluation.violations.map((v) => v.code).toList()}');
  });

  test('PROBE: adding a person to a deficit shift demands an override', () async {
    await insertTemplate(db, 'tpl-1', quota: 3);
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertNeighbor(db, 'n2', name: 'N2');
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');

    final result = await repository.changeAssignment(
      const AssignmentChangeRequest.add(shiftId: 'shift-a', neighborId: 'n2'),
    );
    final evaluated = result.getOrElse(() => throw StateError('x'));
    print('ADD-TO-DEFICIT applied=${evaluated.applied} codes=${evaluated.evaluation.violations.map((v) => v.code).toList()}');
  });

  test('PROBE: substitution can break the minimum of active profiles', () async {
    await insertTemplate(db, 'tpl-1', quota: 3, minActive: 2);
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertNeighbor(db, 'n2', name: 'N2');
    await insertNeighbor(db, 'n3', name: 'N3', profile: 'SUPPORT');
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'a2', 'shift-a', 'n2');
    await db.update('app_settings', {'value': '0'}, where: 'key = ?', whereArgs: ['allow_under_quota']);

    final result = await repository.executeSubstitution(
      shiftId: 'shift-a',
      originalNeighborId: 'n1',
      substituteNeighborId: 'n3',
      effectiveProfile: OperationalProfile.support,
    );
    print('SUB-BREAKS-MINACTIVE isRight=${result.isRight()}');

    final shift = (await repository.getShiftById('shift-a')).getOrElse(() => throw StateError('x'))!;
    print('SUB-BREAKS-MINACTIVE status=${shift.status} active=${shift.activeProfilesCount} effective=${shift.currentCount}');
  });

  test('PROBE: partial audit locks pending assignments forever', () async {
    await insertTemplate(db, 'tpl-1', quota: 2);
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertNeighbor(db, 'n2', name: 'N2');
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1', status: 'PLANIFICADO');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'a2', 'shift-a', 'n2');

    final audit = await repository.auditShiftAttendance(
      shiftId: 'shift-a',
      attendanceMap: {'n1': AttendanceStatus.presente},
    );
    print('PARTIAL-AUDIT auditRight=${audit.isRight()}');

    final shift = (await repository.getShiftById('shift-a')).getOrElse(() => throw StateError('x'))!;
    print('PARTIAL-AUDIT status=${shift.status} assignments=${shift.assignments.map((a) => '${a.neighborId}:${a.attendanceStatus}').toList()}');

    final second = await repository.auditShiftAttendance(
      shiftId: 'shift-a',
      attendanceMap: {'n2': AttendanceStatus.falta},
    );
    print('PARTIAL-AUDIT secondRight=${second.isRight()}');
  });

  test('PROBE: editing a neighbor overwrites the trigger-maintained balance', () async {
    await insertNeighbor(db, 'n1', name: 'N1');
    final stale = (await neighborRepository.getNeighborById('n1')).getOrElse(() => throw StateError('x'))!;
    await neighborRepository.updateBalance(
      neighborId: 'n1',
      delta: -1,
      reason: LedgerReason.inasistencia,
    );
    final afterLedger = (await neighborRepository.getNeighborById('n1')).getOrElse(() => throw StateError('x'))!;
    print('STALE-BALANCE afterLedger=${afterLedger.balance}');

    await neighborRepository.updateNeighbor(
      NeighborEntity(
        id: stale.id,
        fullName: 'N1 renamed',
        phone: stale.phone,
        gender: stale.gender,
        operationalProfile: stale.operationalProfile,
        baseSquadId: stale.baseSquadId,
        balance: stale.balance, // 0, captured before the ledger move
        isActive: stale.isActive,
        notes: stale.notes,
      ),
    );
    final afterEdit = (await neighborRepository.getNeighborById('n1')).getOrElse(() => throw StateError('x'))!;
    final ledger = (await neighborRepository.getLedgerHistory('n1')).getOrElse(() => throw StateError('x'));
    print('STALE-BALANCE afterEdit=${afterEdit.balance} ledgerSum=${ledger.fold<int>(0, (s, r) => s + r.delta)}');
  });

  test('PROBE: moving a ledger row between neighbors corrupts balances', () async {
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertNeighbor(db, 'n2', name: 'N2');
    await db.insert('balance_ledger_records', {
      'id': 'l1',
      'neighbor_id': 'n1',
      'delta': -2,
      'reason': 'AJUSTE_MANUAL_ADMIN',
    });
    final before1 = (await neighborRepository.getNeighborById('n1')).getOrElse(() => throw StateError('x'))!.balance;
    final before2 = (await neighborRepository.getNeighborById('n2')).getOrElse(() => throw StateError('x'))!.balance;
    await db.update('balance_ledger_records', {'neighbor_id': 'n2'}, where: 'id = ?', whereArgs: ['l1']);
    final after1 = (await neighborRepository.getNeighborById('n1')).getOrElse(() => throw StateError('x'))!.balance;
    final after2 = (await neighborRepository.getNeighborById('n2')).getOrElse(() => throw StateError('x'))!.balance;
    print('LEDGER-MOVE n1 $before1->$after1 n2 $before2->$after2 (expected n1=0 n2=-2)');
  });

  test('PROBE: ledger created_at is UTC but parsed as local', () async {
    await insertNeighbor(db, 'n1', name: 'N1');
    await neighborRepository.updateBalance(
      neighborId: 'n1',
      delta: 1,
      reason: LedgerReason.coberturaVoluntaria,
    );
    final raw = (await db.query('balance_ledger_records')).single['created_at'] as String;
    final record = (await neighborRepository.getLedgerHistory('n1')).getOrElse(() => throw StateError('x')).single;
    print('LEDGER-TIME raw=$raw utcNow=${DateTime.now().toUtc()} parsed=${record.createdAt} parsedIsUtc=${record.createdAt.isUtc}');
  });
}
