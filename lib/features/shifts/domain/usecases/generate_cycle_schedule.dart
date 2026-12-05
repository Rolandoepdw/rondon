import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import 'package:rondon/core/error/failures.dart';
import 'package:rondon/core/usecases/usecase.dart';
import 'package:rondon/features/neighbors/domain/entities/base_squad.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/neighbors/domain/repositories/base_squad_repository.dart';
import 'package:rondon/features/neighbors/domain/repositories/neighbor_repository.dart';
import 'package:rondon/features/settings/domain/repositories/settings_repository.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_exception.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/shifts/domain/repositories/schedule_exception_repository.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_repository.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_template_repository.dart';
import 'package:rondon/features/shifts/domain/services/schedule_planner.dart';

class GenerateCycleSchedule implements UseCase<void, GenerateParams> {
  final INeighborRepository neighborRepository;
  final IBaseSquadRepository squadRepository;
  final IShiftTemplateRepository templateRepository;
  final IShiftRepository shiftRepository;
  final ISettingsRepository settingsRepository;
  final IScheduleExceptionRepository? exceptionRepository;
  final SchedulePlanner planner;

  GenerateCycleSchedule({
    required this.neighborRepository,
    required this.squadRepository,
    required this.templateRepository,
    required this.shiftRepository,
    required this.settingsRepository,
    this.exceptionRepository,
    SchedulePlanner? planner,
  }) : planner = planner ?? SchedulePlanner();

  @override
  Future<Either<Failure, void>> call(GenerateParams params) async {
    final start = _dateOnly(params.startDate);
    final end = _dateOnly(params.endDate);
    if (end.isBefore(start)) {
      return const Left(
        ValidationFailure('La fecha final debe ser posterior a la inicial'),
      );
    }

    final templatesEither = await templateRepository.getActiveTemplates();
    final squadsEither = await squadRepository.getAllSquads();
    final neighborsEither = await neighborRepository.getAllNeighbors(
      onlyActive: true,
    );
    final minDaysEither = await settingsRepository.getMinDaysBetweenShifts();

    return templatesEither.fold(
      (failure) => Left(failure),
      (templates) => squadsEither.fold(
        (failure) => Left(failure),
        (squads) => neighborsEither.fold(
          (failure) => Left(failure),
          (neighbors) => minDaysEither.fold(
            (failure) => Left(failure),
            (minDays) => _generate(
              start: start,
              end: end,
              templates: templates,
              squads: squads,
              neighbors: neighbors,
              minDays: minDays,
            ),
          ),
        ),
      ),
    );
  }

  Future<Either<Failure, void>> _generate({
    required DateTime start,
    required DateTime end,
    required List<ShiftTemplateEntity> templates,
    required List<BaseSquadEntity> squads,
    required List<NeighborEntity> neighbors,
    required int minDays,
  }) async {
    if (templates.isEmpty) {
      return const Left(
        ValidationFailure('No hay plantillas activas para planificar'),
      );
    }

    // Existing shifts close to the window matter for rest: a shift three days
    // before or after a generated date must still block the assignment.
    // Calendar arithmetic, not Duration, so DST changes do not repeat a day.
    final buffer = minDays + 1;
    final windowStart = DateTime(start.year, start.month, start.day - buffer);
    final windowEnd = DateTime(end.year, end.month, end.day + buffer);
    final existingEither = await shiftRepository.getShiftsByDateRange(
      windowStart,
      windowEnd,
    );

    final exceptionEither = exceptionRepository == null
        ? const Right<Failure, List<ScheduleExceptionEntity>>([])
        : await exceptionRepository!.getExceptions(start, end);

    return existingEither.fold((failure) => Left(failure), (
      existingShifts,
    ) async {
      return exceptionEither.fold((failure) => Left(failure), (
        exceptions,
      ) async {
        final existingKeys = <String>{};
        final workDates = <String, List<DateTime>>{};

        for (final shift in existingShifts) {
          final shiftDate = _dateOnly(shift.date);
          if (!shiftDate.isBefore(start) && !shiftDate.isAfter(end)) {
            existingKeys.add(_shiftKey(shiftDate, shift.shiftTemplateId));
          }
          for (final assignment in shift.assignments) {
            if (assignment.attendanceStatus == AttendanceStatus.falta) continue;
            workDates
                .putIfAbsent(assignment.neighborId, () => [])
                .add(shiftDate);
          }
        }

        final excludedKeys = <String>{};
        for (final exception in exceptions) {
          final date = _dateOnly(exception.date);
          if (date.isBefore(start) || date.isAfter(end)) continue;
          if (exception.appliesToAllTemplates) {
            for (final template in templates) {
              excludedKeys.add(_shiftKey(date, template.id));
            }
          } else {
            excludedKeys.add(_shiftKey(date, exception.shiftTemplateId!));
          }
        }

        final generated = planner.plan(
          startDate: start,
          endDate: end,
          templates: templates,
          squads: squads,
          neighbors: neighbors,
          minDaysBetweenShifts: minDays,
          existingShiftKeys: existingKeys,
          existingWorkDates: workDates,
          excludedShiftKeys: excludedKeys,
        );

        if (generated.isEmpty) return const Right(null);
        return shiftRepository.saveGeneratedShifts(generated);
      });
    });
  }

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  String _shiftKey(DateTime date, String templateId) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}|$templateId';
}

class GenerateParams extends Equatable {
  final DateTime startDate;
  final DateTime endDate;

  const GenerateParams({required this.startDate, required this.endDate});

  @override
  List<Object?> get props => [startDate, endDate];
}
