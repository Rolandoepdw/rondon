import 'package:dartz/dartz.dart';
import 'package:rondon/core/error/failures.dart';
import 'package:rondon/core/utils/app_logger.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_exception.dart';
import 'package:rondon/features/shifts/domain/repositories/schedule_exception_repository.dart';

class ScheduleExceptionRepositoryImpl implements IScheduleExceptionRepository {
  final AppDatabase appDatabase;

  ScheduleExceptionRepositoryImpl({required this.appDatabase});

  @override
  Future<Either<Failure, List<ScheduleExceptionEntity>>> getExceptions(
    DateTime start,
    DateTime end,
  ) async {
    try {
      final db = await appDatabase.database;
      final rows = await db.rawQuery(
        '''
        SELECT e.*, t.name AS shift_template_name
        FROM schedule_exceptions e
        LEFT JOIN shift_templates t ON e.shift_template_id = t.id
        WHERE e.date BETWEEN ? AND ?
        ORDER BY e.date ASC, t.display_order ASC
      ''',
        [_dateString(start), _dateString(end)],
      );
      return Right(rows.map(ScheduleExceptionEntity.fromMap).toList());
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> addException(
    ScheduleExceptionEntity exception,
  ) async {
    try {
      final db = await appDatabase.database;
      final date = _dateString(exception.date);
      final duplicate = await db.query(
        'schedule_exceptions',
        where: exception.shiftTemplateId == null
            ? 'date = ? AND shift_template_id IS NULL'
            : 'date = ? AND shift_template_id = ?',
        whereArgs: exception.shiftTemplateId == null
            ? [date]
            : [date, exception.shiftTemplateId],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        return const Left(
          ValidationFailure('Esa excepción ya existe para la fecha indicada.'),
        );
      }
      AppLogger.create(
        'EXCEPTIONS',
        'Adding exception for $date '
            '(template: ${exception.shiftTemplateId ?? 'all'})',
      );
      await db.insert('schedule_exceptions', {
        'id': exception.id,
        'date': date,
        'shift_template_id': exception.shiftTemplateId,
        'reason': exception.reason,
      });
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> deleteException(String id) async {
    try {
      final db = await appDatabase.database;
      AppLogger.delete('EXCEPTIONS', 'Deleting exception $id');
      await db.delete('schedule_exceptions', where: 'id = ?', whereArgs: [id]);
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  String _dateString(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
