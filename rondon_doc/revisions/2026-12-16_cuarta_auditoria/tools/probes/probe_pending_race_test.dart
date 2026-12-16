// ignore_for_file: avoid_print
import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/error/failures.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/data/repositories/base_squad_repository_impl.dart';
import 'package:rondon/features/neighbors/data/repositories/neighbor_repository_impl.dart';
import 'package:rondon/features/settings/data/repositories/settings_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/schedule_exception_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/shift_template_repository_impl.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_repository.dart';
import 'package:rondon/features/shifts/domain/usecases/audit_shift_attendance.dart';
import 'package:rondon/features/shifts/domain/usecases/execute_substitution.dart';
import 'package:rondon/features/shifts/domain/usecases/generate_cycle_schedule.dart';
import 'package:rondon/features/shifts/domain/usecases/get_replacement_candidates.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';

import '_audit_support.dart';

class _GatedShiftRepository extends ShiftRepositoryImpl {
  int? gatedOffset;
  Completer<void>? gate;

  _GatedShiftRepository({required super.appDatabase, super.now});

  @override
  Future<Either<Failure, PendingAuditPage>> getPendingAudits({
    int limit = 20,
    int offset = 0,
  }) async {
    if (gatedOffset != null && offset == gatedOffset) {
      await gate!.future;
    }
    return super.getPendingAudits(limit: limit, offset: offset);
  }
}

void main() {
  setUpAll(AuditHarness.initFfi);

  test('PROBE: a dashboard refresh during load-more skips pending rows',
      () async {
    await AuditHarness.reset();
    final appDatabase = AppDatabase.instance;
    final db = await appDatabase.database;
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'N1');
    final start = DateTime(2025, 1, 1);
    for (var day = 0; day < 120; day++) {
      final date = DateTime(start.year, start.month, start.day + day);
      await insertShift(db, 's-$day', dateString(date), 'tpl-1');
    }

    final repository = _GatedShiftRepository(
      appDatabase: appDatabase,
      now: () => DateTime(2026, 12, 16, 12),
    );
    final neighborRepository = NeighborRepositoryImpl(
      appDatabase: appDatabase,
    );
    final settingsRepository = SettingsRepositoryImpl(
      appDatabase: appDatabase,
    );
    final templateRepository = ShiftTemplateRepositoryImpl(
      appDatabase: appDatabase,
    );
    final squadRepository = BaseSquadRepositoryImpl(
      appDatabase: appDatabase,
    );
    final exceptionRepository = ScheduleExceptionRepositoryImpl(
      appDatabase: appDatabase,
      now: () => DateTime(2026, 12, 16, 12),
    );
    final cubit = ShiftsCubit(
      repository: repository,
      generateCycleSchedule: GenerateCycleSchedule(
        neighborRepository: neighborRepository,
        squadRepository: squadRepository,
        templateRepository: templateRepository,
        shiftRepository: repository,
        settingsRepository: settingsRepository,
        exceptionRepository: exceptionRepository,
      ),
      auditShiftAttendance: AuditShiftAttendance(repository),
      executeSubstitution: ExecuteSubstitution(repository),
      getReplacementCandidates: GetReplacementCandidates(
        neighborRepository: neighborRepository,
        shiftRepository: repository,
        settingsRepository: settingsRepository,
      ),
    );

    await cubit.loadPendingAudits(limit: 100, offset: 0);
    final initialIds = cubit.state.pendingAuditShifts
        .map((shift) => shift.id)
        .toSet();
    print('RACE initial=${initialIds.length} total=${cubit.state.pendingAuditTotal}');

    repository.gatedOffset = 100;
    repository.gate = Completer<void>();
    final appendFuture = cubit.loadPendingAudits(
      limit: 100,
      offset: 100,
      append: true,
    );

    // Let the append query start and block on the gate, then overwrite the
    // pending slice with the 7-row dashboard page.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await cubit.loadDashboard();
    final dashboardIds = cubit.state.pendingAuditShifts
        .map((shift) => shift.id)
        .toSet();
    print(
      'RACE after-dashboard=${dashboardIds.length} '
      'total=${cubit.state.pendingAuditTotal}',
    );

    repository.gate!.complete();
    await appendFuture;

    final finalIds = cubit.state.pendingAuditShifts
        .map((shift) => shift.id)
        .toSet();
    final missing = {
      for (var day = 0; day < 120; day++) 's-$day',
    }.difference(finalIds);
    print(
      'RACE final=${finalIds.length} total=${cubit.state.pendingAuditTotal} '
      'missing=${missing.length} missingSample=${missing.take(5).toList()}',
    );

    await cubit.close();
    await appDatabase.close();
    AppDatabase.databasePathOverride = null;
  });
}
