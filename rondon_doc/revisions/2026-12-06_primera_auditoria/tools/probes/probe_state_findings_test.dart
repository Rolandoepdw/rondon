// ignore_for_file: avoid_print
import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/error/failures.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/data/repositories/base_squad_repository_impl.dart';
import 'package:rondon/features/neighbors/data/repositories/neighbor_repository_impl.dart';
import 'package:rondon/features/settings/data/repositories/settings_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/shift_template_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_repository.dart';
import 'package:rondon/features/shifts/domain/usecases/audit_shift_attendance.dart';
import 'package:rondon/features/shifts/domain/usecases/execute_substitution.dart';
import 'package:rondon/features/shifts/domain/usecases/generate_cycle_schedule.dart';
import 'package:rondon/features/shifts/domain/usecases/get_replacement_candidates.dart';
import 'package:rondon/features/shifts/presentation/cubit/shift_editor_cubit.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';

import '_review_support.dart';

class _SlowShiftRepository extends Mock implements IShiftRepository {}

void main() {
  setUpAll(ReviewHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;

  setUp(() async {
    await ReviewHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('PROBE: dashboard forgets audits older than 45 days', () async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String d(int offset) {
      final value = DateTime(today.year, today.month, today.day + offset);
      return '${value.year.toString().padLeft(4, '0')}-'
          '${value.month.toString().padLeft(2, '0')}-'
          '${value.day.toString().padLeft(2, '0')}';
    }

    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertShift(db, 'old', d(-60), 'tpl-1');
    await insertShift(db, 'recent', d(-10), 'tpl-1');
    await insertAssignment(db, 'a-old', 'old', 'n1');
    await insertAssignment(db, 'a-recent', 'recent', 'n1');

    final shiftRepository = ShiftRepositoryImpl(appDatabase: appDatabase);
    final neighbors = NeighborRepositoryImpl(appDatabase: appDatabase);
    final squads = BaseSquadRepositoryImpl(appDatabase: appDatabase);
    final templates = ShiftTemplateRepositoryImpl(appDatabase: appDatabase);
    final settings = SettingsRepositoryImpl(appDatabase: appDatabase);

    final cubit = ShiftsCubit(
      repository: shiftRepository,
      generateCycleSchedule: GenerateCycleSchedule(
        neighborRepository: neighbors,
        squadRepository: squads,
        templateRepository: templates,
        shiftRepository: shiftRepository,
        settingsRepository: settings,
      ),
      auditShiftAttendance: AuditShiftAttendance(shiftRepository),
      executeSubstitution: ExecuteSubstitution(shiftRepository),
      getReplacementCandidates: GetReplacementCandidates(
        neighborRepository: neighbors,
        shiftRepository: shiftRepository,
        settingsRepository: settings,
      ),
    );
    await cubit.loadDashboard();
    print('DASHBOARD-CUTOFF pending=${cubit.state.pendingAuditShifts.map((s) => s.id).toList()}');
    await cubit.close();
  });

  test('PROBE: template edits rewrite the meaning of past shifts', () async {
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertShift(db, 'past', '2026-01-01', 'tpl-1', status: 'AUDITADO');
    await insertAssignment(db, 'a1', 'past', 'n1', status: 'PRESENTE');

    final repository = ShiftRepositoryImpl(appDatabase: appDatabase);
    final before = (await repository.getShiftById('past')).getOrElse(() => throw StateError('x'))!;
    await db.update(
      'shift_templates',
      {'target_quota': 3, 'name': 'Renamed timeline'},
      where: 'id = ?',
      whereArgs: ['tpl-1'],
    );
    final after = (await repository.getShiftById('past')).getOrElse(() => throw StateError('x'))!;
    print('TEMPLATE-HISTORY before quota=${before.template!.targetQuota} deficit=${before.isCoverageDeficit} '
        'after quota=${after.template!.targetQuota} deficit=${after.isCoverageDeficit} name=${after.template!.name}');
  });

  test('PROBE: closing the editor while a load is in flight throws', () async {
    final repository = _SlowShiftRepository();
    final completer = Completer<Either<Failure, List<ScheduledShiftEntity>>>();
    when(
      () => repository.getShiftsByDateRange(any(), any()),
    ).thenAnswer((_) => completer.future);

    final cubit = ShiftEditorCubit(
      shiftRepository: repository,
      neighborRepository: NeighborRepositoryImpl(appDatabase: appDatabase),
    );
    final future = cubit.loadTargets(DateTime(2026, 11, 1), DateTime(2026, 11, 2));
    await cubit.close();
    completer.complete(const Right([]));
    Object? error;
    try {
      await future;
    } catch (e) {
      error = e;
    }
    print('EMIT-AFTER-CLOSE error=$error');
  });

  test('PROBE: an older, slower range load can overwrite a newer one', () async {
    final repository = _SlowShiftRepository();
    final first = Completer<Either<Failure, List<ScheduledShiftEntity>>>();
    final second = Completer<Either<Failure, List<ScheduledShiftEntity>>>();
    var calls = 0;
    when(
      () => repository.getShiftsByDateRange(any(), any()),
    ).thenAnswer((_) {
      calls++;
      return calls == 1 ? first.future : second.future;
    });

    final cubit = ShiftsCubit(
      repository: repository,
      generateCycleSchedule: GenerateCycleSchedule(
        neighborRepository: NeighborRepositoryImpl(appDatabase: appDatabase),
        squadRepository: BaseSquadRepositoryImpl(appDatabase: appDatabase),
        templateRepository: ShiftTemplateRepositoryImpl(appDatabase: appDatabase),
        shiftRepository: repository,
        settingsRepository: SettingsRepositoryImpl(appDatabase: appDatabase),
      ),
      auditShiftAttendance: AuditShiftAttendance(repository),
      executeSubstitution: ExecuteSubstitution(repository),
      getReplacementCandidates: GetReplacementCandidates(
        neighborRepository: NeighborRepositoryImpl(appDatabase: appDatabase),
        shiftRepository: repository,
        settingsRepository: SettingsRepositoryImpl(appDatabase: appDatabase),
      ),
    );

    final oldLoad = cubit.loadRange(DateTime(2026, 10, 1), DateTime(2026, 10, 31));
    final newLoad = cubit.loadRange(DateTime(2026, 11, 1), DateTime(2026, 11, 30));

    final november = ScheduledShiftEntity(
      id: 'nov',
      date: DateTime(2026, 11, 10),
      shiftTemplateId: 'tpl-1',
      status: ShiftStatus.planificado,
    );
    final october = ScheduledShiftEntity(
      id: 'oct',
      date: DateTime(2026, 10, 10),
      shiftTemplateId: 'tpl-1',
      status: ShiftStatus.planificado,
    );

    // The newer request finishes first, then the older one overwrites it.
    second.complete(Right([november]));
    await Future<void>.delayed(Duration.zero);
    first.complete(Right([october]));
    await Future.wait([oldLoad, newLoad]);
    print('RANGE-RACE rangeStart=${cubit.state.rangeStart} ids=${cubit.state.rangeShifts.map((s) => s.id).toList()}');
    await cubit.close();
  });
}
