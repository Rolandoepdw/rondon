import 'package:dartz/dartz.dart';
import 'package:rondon/core/error/failures.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_exception.dart';

class ScheduleExceptionPreview {
  final List<String> safeShiftIds;
  final int blockedCount;
  final String? blockedReason;

  const ScheduleExceptionPreview({
    required this.safeShiftIds,
    required this.blockedCount,
    this.blockedReason,
  });

  int get safeCount => safeShiftIds.length;
  bool get canApply => blockedCount == 0;
}

abstract class IScheduleExceptionRepository {
  Future<Either<Failure, List<ScheduleExceptionEntity>>> getExceptions(
    DateTime start,
    DateTime end,
  );
  Future<Either<Failure, void>> addException(ScheduleExceptionEntity exception);

  /// Shows which existing shifts would be removed by the exception. A shift is
  /// safe only when it is not audited, has no attendance decision and has no
  /// ledger movement.
  Future<Either<Failure, ScheduleExceptionPreview>> previewCleanup({
    required DateTime date,
    String? shiftTemplateId,
  });

  /// Creates the exception and deletes the safe shifts in one transaction.
  /// Returns the number of removed shifts.
  Future<Either<Failure, int>> createExceptionWithCleanup(
    ScheduleExceptionEntity exception,
  );

  Future<Either<Failure, void>> deleteException(String id);
}
