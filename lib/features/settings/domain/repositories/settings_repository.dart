import 'package:dartz/dartz.dart';
import 'package:rondon/core/error/failures.dart';

abstract class ISettingsRepository {
  Future<Either<Failure, int>> getMinDaysBetweenShifts();
  Future<Either<Failure, void>> setMinDaysBetweenShifts(int days);
  Future<Either<Failure, bool>> getAllowUnderQuota();
  Future<Either<Failure, void>> setAllowUnderQuota(bool allow);
  Future<Either<Failure, String>> getMorningNotificationTime();
  Future<Either<Failure, void>> setMorningNotificationTime(String time);
  Future<Either<Failure, String>> getEveningNotificationTime();
  Future<Either<Failure, void>> setEveningNotificationTime(String time);
  Future<Either<Failure, bool>> getNotificationsEnabled();
  Future<Either<Failure, void>> setNotificationsEnabled(bool enabled);
  Future<Either<Failure, bool>> getMorningReminderEnabled();
  Future<Either<Failure, void>> setMorningReminderEnabled(bool enabled);
  Future<Either<Failure, bool>> getEveningReminderEnabled();
  Future<Either<Failure, void>> setEveningReminderEnabled(bool enabled);
}
