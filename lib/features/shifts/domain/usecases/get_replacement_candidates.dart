import 'package:dartz/dartz.dart';
import 'package:equatable/equatable.dart';

import 'package:rondon/core/error/failures.dart';
import 'package:rondon/core/usecases/usecase.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/neighbors/domain/repositories/neighbor_repository.dart';
import 'package:rondon/features/settings/domain/repositories/settings_repository.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_repository.dart';

class GetReplacementCandidates
    implements UseCase<List<NeighborCandidate>, ReplacementParams> {
  final INeighborRepository neighborRepository;
  final IShiftRepository shiftRepository;
  final ISettingsRepository settingsRepository;
  static const int _neverWorkedFallbackDays = 9999;

  GetReplacementCandidates({
    required this.neighborRepository,
    required this.shiftRepository,
    required this.settingsRepository,
  });

  @override
  Future<Either<Failure, List<NeighborCandidate>>> call(
    ReplacementParams params,
  ) async {
    final minDaysEither = await settingsRepository.getMinDaysBetweenShifts();
    final neighborsEither = await neighborRepository.getAllNeighbors(
      onlyActive: true,
    );
    final shiftEither = await shiftRepository.getShiftById(params.shiftId);

    return minDaysEither.fold(
      (failure) => Left(failure),
      (minDays) => neighborsEither.fold(
        (failure) => Left(failure),
        (neighbors) => shiftEither.fold((failure) => Left(failure), (
          shift,
        ) async {
          if (shift == null) {
            return const Left(ValidationFailure('Turno no encontrado'));
          }

          final alreadyAssigned = shift.assignments
              .map((a) => a.neighborId)
              .toSet();
          final targetDate = _dateOnly(shift.date);
          final candidates = <NeighborCandidate>[];

          for (final neighbor in neighbors) {
            if (neighbor.id == params.originalNeighborId) continue;
            if (alreadyAssigned.contains(neighbor.id)) continue;
            if (!_isGenderCompatible(neighbor, shift.template)) continue;

            final lastDateEither = await shiftRepository
                .getLastAssignedShiftDate(neighbor.id, targetDate);
            final lastDateFailure = lastDateEither.fold<Failure?>(
              (failure) => failure,
              (_) => null,
            );
            if (lastDateFailure != null) return Left(lastDateFailure);
            final lastDate = lastDateEither.getOrElse(() => null);

            final restConflict = await shiftRepository.hasShiftWithinRestWindow(
              neighbor.id,
              targetDate,
              minDays,
            );
            final restFailure = restConflict.fold<Failure?>(
              (failure) => failure,
              (_) => null,
            );
            if (restFailure != null) return Left(restFailure);
            if (restConflict.getOrElse(() => true)) continue;
            if (lastDate != null &&
                _daysBetween(lastDate, targetDate) <= minDays) {
              continue;
            }

            candidates.add(
              NeighborCandidate(
                neighbor: neighbor,
                lastShiftDate: lastDate,
                effectiveProfile: _effectiveProfile(neighbor, shift.template),
              ),
            );
          }

          candidates.sort((a, b) => _compareCandidates(a, b, targetDate));
          return Right(candidates);
        }),
      ),
    );
  }

  bool _isGenderCompatible(
    NeighborEntity neighbor,
    ShiftTemplateEntity? template,
  ) {
    if (template == null) return true;
    switch (template.allowedGender) {
      case AllowedGenderPolicy.femaleOnly:
        return neighbor.gender == Gender.female;
      case AllowedGenderPolicy.maleOnly:
      case AllowedGenderPolicy.mixed:
        return true;
    }
  }

  OperationalProfile _effectiveProfile(
    NeighborEntity neighbor,
    ShiftTemplateEntity? template,
  ) {
    if (template?.allowedGender == AllowedGenderPolicy.maleOnly &&
        neighbor.gender == Gender.female) {
      return OperationalProfile.support;
    }
    return neighbor.operationalProfile;
  }

  int _compareCandidates(
    NeighborCandidate a,
    NeighborCandidate b,
    DateTime targetDate,
  ) {
    if (a.neighbor.balance != b.neighbor.balance) {
      return a.neighbor.balance.compareTo(b.neighbor.balance);
    }

    final daysA = a.lastShiftDate != null
        ? _daysBetween(a.lastShiftDate!, targetDate)
        : _neverWorkedFallbackDays;
    final daysB = b.lastShiftDate != null
        ? _daysBetween(b.lastShiftDate!, targetDate)
        : _neverWorkedFallbackDays;

    if (daysA != daysB) {
      return daysB.compareTo(daysA);
    }

    return a.neighbor.fullName.compareTo(b.neighbor.fullName);
  }

  int _daysBetween(DateTime a, DateTime b) {
    final utcA = DateTime.utc(a.year, a.month, a.day);
    final utcB = DateTime.utc(b.year, b.month, b.day);
    return utcB.difference(utcA).inDays;
  }

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);
}

class NeighborCandidate extends Equatable {
  final NeighborEntity neighbor;
  final DateTime? lastShiftDate;
  final OperationalProfile effectiveProfile;

  const NeighborCandidate({
    required this.neighbor,
    this.lastShiftDate,
    required this.effectiveProfile,
  });

  @override
  List<Object?> get props => [neighbor, lastShiftDate, effectiveProfile];
}

class ReplacementParams extends Equatable {
  final String shiftId;
  final String originalNeighborId;

  const ReplacementParams({
    required this.shiftId,
    required this.originalNeighborId,
  });

  @override
  List<Object?> get props => [shiftId, originalNeighborId];
}
