import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';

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

import '../support/db_harness.dart';
import '../support/shift_fixtures.dart';

class _GatedShiftRepository extends ShiftRepositoryImpl {
  int? gatedOffset;
  Completer<void>? entered;
  Completer<void>? gate;

  _GatedShiftRepository({required super.appDatabase, super.now});

  @override
  Future<Either<Failure, PendingAuditPage>> getPendingAudits({
    int limit = 20,
    int offset = 0,
  }) async {
    if (gatedOffset != null && offset == gatedOffset) {
      if (entered != null && !entered!.isCompleted) entered!.complete();
      await gate!.future;
    }
    return super.getPendingAudits(limit: limit, offset: offset);
  }
}

void main() {
  setUpAll(DbHarness.initFfi);

  test(
    'a dashboard refresh during load-more keeps all paginated pending rows',
    () async {
      await DbHarness.reset();
      final appDatabase = AppDatabase.instance;
      final db = await appDatabase.database;
      await insertTemplate(db, 'tpl-1', quota: 1);
      await insertNeighbor(db, 'n1', name: 'N1');
      final start = DateTime(2025, 1, 1);
      await db.transaction((txn) async {
        for (var day = 0; day < 120; day++) {
          final date = DateTime(start.year, start.month, start.day + day);
          await txn.insert('scheduled_shifts', {
            'id': 's-$day',
            'date':
                '${date.year.toString().padLeft(4, '0')}-'
                '${date.month.toString().padLeft(2, '0')}-'
                '${date.day.toString().padLeft(2, '0')}',
            'shift_template_id': 'tpl-1',
            'status': 'PLANIFICADO',
          });
        }
      });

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
      final cubit = ShiftsCubit(
        repository: repository,
        generateCycleSchedule: GenerateCycleSchedule(
          neighborRepository: neighborRepository,
          squadRepository: BaseSquadRepositoryImpl(appDatabase: appDatabase),
          templateRepository: ShiftTemplateRepositoryImpl(
            appDatabase: appDatabase,
          ),
          shiftRepository: repository,
          settingsRepository: settingsRepository,
          exceptionRepository: ScheduleExceptionRepositoryImpl(
            appDatabase: appDatabase,
            now: () => DateTime(2026, 12, 16, 12),
          ),
        ),
        auditShiftAttendance: AuditShiftAttendance(repository),
        executeSubstitution: ExecuteSubstitution(repository),
        getReplacementCandidates: GetReplacementCandidates(
          neighborRepository: neighborRepository,
          shiftRepository: repository,
          settingsRepository: settingsRepository,
        ),
      );

      try {
        await cubit.loadPendingAudits(limit: 100, offset: 0);
        expect(cubit.state.pendingSheetShifts.length, 100);
        expect(cubit.state.pendingAuditTotal, 120);

        repository.gatedOffset = 100;
        repository.entered = Completer<void>();
        repository.gate = Completer<void>();
        final appendFuture = cubit.loadPendingAudits(
          limit: 100,
          offset: 100,
          append: true,
        );
        await repository.entered!.future;

        await cubit.loadDashboard();
        expect(cubit.state.pendingAuditShifts.length, 7);
        expect(cubit.state.pendingSheetShifts.length, 100);
        expect(cubit.state.pendingAuditTotal, 120);

        repository.gate!.complete();
        await appendFuture;

        final sheetIds = cubit.state.pendingSheetShifts
            .map((shift) => shift.id)
            .toSet();
        expect(sheetIds.length, 120);
        expect(cubit.state.pendingSheetShifts.length, 120);
        expect(cubit.state.pendingAuditTotal, 120);
        expect(cubit.state.pendingAuditShifts.length, 120);
        final missing = {for (var day = 0; day < 120; day++) 's-$day'}
            .difference(sheetIds);
        expect(missing, isEmpty);
      } finally {
        await cubit.close();
        await appDatabase.close();
        await DbHarness.cleanup();
      }
    },
  );
}
