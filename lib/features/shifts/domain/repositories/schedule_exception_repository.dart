import 'package:dartz/dartz.dart';
import 'package:rondon/core/error/failures.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_exception.dart';

abstract class IScheduleExceptionRepository {
  Future<Either<Failure, List<ScheduleExceptionEntity>>> getExceptions(
    DateTime start,
    DateTime end,
  );
  Future<Either<Failure, void>> addException(ScheduleExceptionEntity exception);
  Future<Either<Failure, void>> deleteException(String id);
}
