import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/assignment_change.dart';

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
    fakeNow = DateTime(2026, 11, 1);
    repository = ShiftRepositoryImpl(
      appDatabase: appDatabase,
      now: () => fakeNow,
    );

    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertTemplate(db, 'tpl-2', quota: 1);
    await insertNeighbor(db, 'n1', name: 'Neighbor One');
    await insertNeighbor(db, 'n2', name: 'Neighbor Two');
    await insertNeighbor(db, 'n3', name: 'Neighbor Three');
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test(
    'swaps two titulares across dates without touching the ledger',
    () async {
      await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
      await insertShift(db, 'shift-b', '2026-11-18', 'tpl-1');
      await insertAssignment(db, 'a1', 'shift-a', 'n1');
      await insertAssignment(db, 'b1', 'shift-b', 'n2');

      final result = await repository.changeAssignment(
        const AssignmentChangeRequest.swap(
          shiftId: 'shift-a',
          neighborId: 'n1',
          targetShiftId: 'shift-b',
          targetNeighborId: 'n2',
        ),
      );

      expect(result.isRight(), true);
      expect(result.getOrElse(() => throw StateError('failure')).applied, true);

      expect(await assignedNeighborIds(db, 'shift-a'), ['n2']);
      expect(await assignedNeighborIds(db, 'shift-b'), ['n1']);
      expect(await ledgerCount(db), 0);

      final log = await db.query('schedule_change_log');
      expect(log.length, 1);
      expect(log.single['action'], 'SWAP');
      expect(log.single['shift_id'], 'shift-a');
      expect(log.single['target_shift_id'], 'shift-b');
    },
  );

  test('requires an override and a reason when the swap breaks rest', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertShift(db, 'shift-b', '2026-11-18', 'tpl-1');
    await insertShift(db, 'shift-c', '2026-11-19', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'b1', 'shift-b', 'n2');
    await insertAssignment(db, 'c1', 'shift-c', 'n1');

    const request = AssignmentChangeRequest.swap(
      shiftId: 'shift-a',
      neighborId: 'n1',
      targetShiftId: 'shift-b',
      targetNeighborId: 'n2',
    );

    final evaluated = await repository.evaluateAssignmentChange(request);
    expect(evaluated.isRight(), true);
    final evaluation = evaluated.getOrElse(() => throw StateError('failure'));
    expect(evaluation.hasSoftViolation, true);
    expect(evaluation.hasHardViolation, false);
    expect(
      evaluation.softViolations.any(
        (v) => v.code == RuleViolationCode.restPeriod,
      ),
      true,
    );

    final withoutOverride = await repository.changeAssignment(request);
    expect(
      withoutOverride.getOrElse(() => throw StateError('failure')).applied,
      false,
    );

    final emptyReason = await repository.changeAssignment(
      AssignmentChangeRequest.swap(
        shiftId: 'shift-a',
        neighborId: 'n1',
        targetShiftId: 'shift-b',
        targetNeighborId: 'n2',
        allowOverride: true,
      ),
    );
    expect(
      emptyReason.getOrElse(() => throw StateError('failure')).applied,
      false,
    );

    final withReason = await repository.changeAssignment(
      const AssignmentChangeRequest.swap(
        shiftId: 'shift-a',
        neighborId: 'n1',
        targetShiftId: 'shift-b',
        targetNeighborId: 'n2',
        allowOverride: true,
        reason: 'Cobertura urgente del día 15',
      ),
    );
    final applied = withReason.getOrElse(() => throw StateError('failure'));
    expect(applied.applied, true);

    final log = await db.query('schedule_change_log');
    expect(log.single['reason'], 'Cobertura urgente del día 15');
    expect(log.single['violations'], isNotNull);
    expect(await ledgerCount(db), 0);
  });

  test('rejects a swap that duplicates a person on the target day', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertShift(db, 'shift-b', '2026-11-18', 'tpl-1');
    await insertShift(db, 'shift-c', '2026-11-15', 'tpl-2');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'b1', 'shift-b', 'n2');
    await insertAssignment(db, 'c1', 'shift-c', 'n2');

    final result = await repository.changeAssignment(
      const AssignmentChangeRequest.swap(
        shiftId: 'shift-a',
        neighborId: 'n1',
        targetShiftId: 'shift-b',
        targetNeighborId: 'n2',
        allowOverride: true,
        reason: 'Intento inválido',
      ),
    );

    final evaluated = result.getOrElse(() => throw StateError('failure'));
    expect(evaluated.applied, false);
    expect(
      evaluated.evaluation.hardViolations.any(
        (v) => v.code == RuleViolationCode.sameDayConflict,
      ),
      true,
    );
  });

  test('rejects changes on audited shifts', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertShift(db, 'shift-b', '2026-11-18', 'tpl-1', status: 'AUDITADO');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'b1', 'shift-b', 'n2');

    final result = await repository.changeAssignment(
      const AssignmentChangeRequest.swap(
        shiftId: 'shift-a',
        neighborId: 'n1',
        targetShiftId: 'shift-b',
        targetNeighborId: 'n2',
      ),
    );

    final evaluated = result.getOrElse(() => throw StateError('failure'));
    expect(evaluated.applied, false);
    expect(
      evaluated.evaluation.hardViolations.any(
        (v) => v.code == RuleViolationCode.shiftAudited,
      ),
      true,
    );
  });

  test('adds an eligible neighbor to a vacancy', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await db.update(
      'shift_templates',
      {'target_quota': 2},
      where: 'id = ?',
      whereArgs: ['tpl-1'],
    );

    final result = await repository.changeAssignment(
      const AssignmentChangeRequest.add(shiftId: 'shift-a', neighborId: 'n2'),
    );

    expect(result.getOrElse(() => throw StateError('failure')).applied, true);
    expect(await assignedNeighborIds(db, 'shift-a'), ['n1', 'n2']);
    expect(await ledgerCount(db), 0);
    expect((await db.query('schedule_change_log')).single['action'], 'ADD');
  });

  test('rejects an inactive neighbor', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await db.update(
      'neighbors',
      {'is_active': 0},
      where: 'id = ?',
      whereArgs: ['n2'],
    );

    final result = await repository.changeAssignment(
      const AssignmentChangeRequest.add(shiftId: 'shift-a', neighborId: 'n2'),
    );

    final evaluated = result.getOrElse(() => throw StateError('failure'));
    expect(evaluated.applied, false);
    expect(
      evaluated.evaluation.hardViolations.any(
        (v) => v.code == RuleViolationCode.neighborInactive,
      ),
      true,
    );
  });

  test('blocks under-quota when the configuration forbids it', () async {
    await db.update(
      'app_settings',
      {'value': '0'},
      where: 'key = ?',
      whereArgs: ['allow_under_quota'],
    );
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');

    final result = await repository.evaluateAssignmentChange(
      const AssignmentChangeRequest.remove(
        shiftId: 'shift-a',
        neighborId: 'n1',
      ),
    );

    final evaluation = result.getOrElse(() => throw StateError('failure'));
    expect(evaluation.hasHardViolation, true);
    expect(
      evaluation.hardViolations.any(
        (v) => v.code == RuleViolationCode.underQuotaNotAllowed,
      ),
      true,
    );
  });

  test('warns when an add goes over quota', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');

    final result = await repository.evaluateAssignmentChange(
      const AssignmentChangeRequest.add(shiftId: 'shift-a', neighborId: 'n2'),
    );

    final evaluation = result.getOrElse(() => throw StateError('failure'));
    expect(evaluation.hasHardViolation, false);
    expect(
      evaluation.softViolations.any(
        (v) => v.code == RuleViolationCode.targetQuota,
      ),
      true,
    );
  });

  test(
    'removes an assignment without a penalty and leaves a deficit',
    () async {
      await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
      await insertAssignment(db, 'a1', 'shift-a', 'n1');

      final result = await repository.changeAssignment(
        const AssignmentChangeRequest.remove(
          shiftId: 'shift-a',
          neighborId: 'n1',
        ),
      );
      expect(result.getOrElse(() => throw StateError('failure')).applied, true);
      expect(await assignedNeighborIds(db, 'shift-a'), isEmpty);
      expect(await ledgerCount(db), 0);
      expect(
        (await db.query(
          'scheduled_shifts',
          where: 'id = ?',
          whereArgs: ['shift-a'],
        )).single['status'],
        'DEFICIT_OPERATIVO',
      );
    },
  );

  test('moves an assignment to an empty target shift', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertShift(db, 'shift-b', '2026-11-18', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'a2', 'shift-a', 'n3');

    final result = await repository.changeAssignment(
      const AssignmentChangeRequest.move(
        shiftId: 'shift-a',
        neighborId: 'n1',
        targetShiftId: 'shift-b',
      ),
    );

    expect(result.getOrElse(() => throw StateError('failure')).applied, true);
    expect(await assignedNeighborIds(db, 'shift-a'), ['n3']);
    expect(await assignedNeighborIds(db, 'shift-b'), ['n1']);
    expect((await db.query('schedule_change_log')).single['action'], 'MOVE');
  });

  test('rejects a move into a full shift', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertShift(db, 'shift-b', '2026-11-18', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'a2', 'shift-a', 'n3');
    await insertAssignment(db, 'b1', 'shift-b', 'n2');

    final result = await repository.changeAssignment(
      const AssignmentChangeRequest.move(
        shiftId: 'shift-a',
        neighborId: 'n1',
        targetShiftId: 'shift-b',
        allowOverride: true,
        reason: 'No debería poder',
      ),
    );

    final evaluated = result.getOrElse(() => throw StateError('failure'));
    expect(evaluated.applied, false);
    expect(
      evaluated.evaluation.hardViolations.any(
        (v) => v.code == RuleViolationCode.slotOccupied,
      ),
      true,
    );
  });

  test('rejects swapping a substitute', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertShift(db, 'shift-b', '2026-11-18', 'tpl-1');
    await insertAssignment(
      db,
      'a1',
      'shift-a',
      'n1',
      isSubstitute: true,
      substituteFor: 'n3',
    );
    await insertAssignment(db, 'b1', 'shift-b', 'n2');

    final result = await repository.changeAssignment(
      const AssignmentChangeRequest.swap(
        shiftId: 'shift-a',
        neighborId: 'n1',
        targetShiftId: 'shift-b',
        targetNeighborId: 'n2',
      ),
    );

    final evaluated = result.getOrElse(() => throw StateError('failure'));
    expect(evaluated.applied, false);
    expect(
      evaluated.evaluation.hardViolations.any(
        (v) => v.code == RuleViolationCode.substituteNotAllowed,
      ),
      true,
    );
  });

  test('same-day hard conflict is not hidden behind a soft rest warning', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertShift(db, 'shift-b', '2026-11-18', 'tpl-1');
    await insertShift(db, 'shift-c', '2026-11-17', 'tpl-2');
    await insertShift(db, 'shift-d', '2026-11-18', 'tpl-2');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'b1', 'shift-b', 'n2');
    // Insert the soft rest conflict first; the same-day hard conflict is later.
    await insertAssignment(db, 'c1', 'shift-c', 'n1');
    await insertAssignment(db, 'd1', 'shift-d', 'n1');

    final result = await repository.evaluateAssignmentChange(
      const AssignmentChangeRequest.swap(
        shiftId: 'shift-a',
        neighborId: 'n1',
        targetShiftId: 'shift-b',
        targetNeighborId: 'n2',
      ),
    );

    final evaluation = result.getOrElse(() => throw StateError('failure'));
    expect(evaluation.hasHardViolation, true);
    expect(
      evaluation.hardViolations.any(
        (v) => v.code == RuleViolationCode.sameDayConflict,
      ),
      true,
    );
  });

  test(
    'adding a person to a deficit shift does not require an override',
    () async {
      await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
      await db.update(
        'shift_templates',
        {'target_quota': 3},
        where: 'id = ?',
        whereArgs: ['tpl-1'],
      );
      await insertAssignment(db, 'a1', 'shift-a', 'n1');

      final result = await repository.changeAssignment(
        const AssignmentChangeRequest.add(shiftId: 'shift-a', neighborId: 'n2'),
      );

      expect(result.getOrElse(() => throw StateError('failure')).applied, true);
      expect(await assignedNeighborIds(db, 'shift-a'), ['n1', 'n2']);
    },
  );

  test('rejects planning changes on past shifts', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    fakeNow = DateTime(2026, 12, 1);

    final result = await repository.changeAssignment(
      const AssignmentChangeRequest.add(shiftId: 'shift-a', neighborId: 'n2'),
    );

    final evaluation = result.getOrElse(() => throw StateError('failure'));
    expect(evaluation.applied, false);
    expect(
      evaluation.evaluation.hardViolations.any(
        (v) => v.code == RuleViolationCode.pastShiftLocked,
      ),
      true,
    );
  });

  test('rejects a man in a women-only shift even with override', () async {
    await insertTemplate(db, 'tpl-women', quota: 1, policy: 'FEMALE_ONLY');
    await insertShift(db, 'shift-women', '2026-11-15', 'tpl-women');

    final result = await repository.changeAssignment(
      const AssignmentChangeRequest.add(
        shiftId: 'shift-women',
        neighborId: 'n1',
        allowOverride: true,
        reason: 'No debería poder',
      ),
    );

    final evaluation = result.getOrElse(() => throw StateError('failure'));
    expect(evaluation.applied, false);
    expect(
      evaluation.evaluation.hardViolations.any(
        (v) => v.code == RuleViolationCode.genderPolicy,
      ),
      true,
    );
  });

  test('rejects swapping an inactive target neighbor', () async {
    await insertShift(db, 'shift-a', '2026-11-15', 'tpl-1');
    await insertShift(db, 'shift-b', '2026-11-18', 'tpl-1');
    await insertAssignment(db, 'a1', 'shift-a', 'n1');
    await insertAssignment(db, 'b1', 'shift-b', 'n2');
    await db.update(
      'neighbors',
      {'is_active': 0},
      where: 'id = ?',
      whereArgs: ['n2'],
    );

    final result = await repository.evaluateAssignmentChange(
      const AssignmentChangeRequest.swap(
        shiftId: 'shift-a',
        neighborId: 'n1',
        targetShiftId: 'shift-b',
        targetNeighborId: 'n2',
      ),
    );

    final evaluation = result.getOrElse(() => throw StateError('failure'));
    expect(evaluation.hasHardViolation, true);
    expect(
      evaluation.hardViolations.any(
        (v) => v.code == RuleViolationCode.neighborInactive,
      ),
      true,
    );
  });
}
