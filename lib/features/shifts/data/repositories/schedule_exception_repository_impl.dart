import 'package:dartz/dartz.dart';
import 'package:sqflite/sqflite.dart';
import 'package:rondon/core/error/failures.dart';
import 'package:rondon/core/utils/app_logger.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/data/repositories/change_log_writer.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_change_log_entry.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_exception.dart';
import 'package:rondon/features/shifts/domain/repositories/schedule_exception_repository.dart';

class ScheduleExceptionRepositoryImpl implements IScheduleExceptionRepository {
  final AppDatabase appDatabase;
  final DateTime Function() now;

  ScheduleExceptionRepositoryImpl({
    required this.appDatabase,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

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
      return await db.transaction<Either<Failure, void>>((txn) async {
        final dateError = _futureDateError(exception.date);
        if (dateError != null) {
          return Left(ValidationFailure(dateError));
        }
        final duplicate = await _findDuplicate(txn, exception);
        if (duplicate) {
          return const Left(
            ValidationFailure(
              'Esa excepción ya existe para la fecha indicada.',
            ),
          );
        }
        await txn.insert('schedule_exceptions', _exceptionMap(exception));
        return const Right(null);
      });
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, ScheduleExceptionPreview>> previewCleanup({
    required DateTime date,
    String? shiftTemplateId,
  }) async {
    try {
      final db = await appDatabase.database;
      return Right(
        await _preview(db, date: date, shiftTemplateId: shiftTemplateId),
      );
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, int>> createExceptionWithCleanup(
    ScheduleExceptionEntity exception,
  ) async {
    try {
      final db = await appDatabase.database;
      return await db.transaction<Either<Failure, int>>((txn) async {
        final dateError = _futureDateError(exception.date);
        if (dateError != null) {
          return Left(ValidationFailure(dateError));
        }
        if (await _findDuplicate(txn, exception)) {
          return const Left(
            ValidationFailure(
              'Esa excepción ya existe para la fecha indicada.',
            ),
          );
        }

        final preview = await _preview(
          txn,
          date: exception.date,
          shiftTemplateId: exception.shiftTemplateId,
        );
        if (!preview.canApply) {
          return Left(
            ValidationFailure(
              preview.blockedReason ??
                  'Hay turnos que no se pueden eliminar para esta excepción.',
            ),
          );
        }

        for (final shiftId in preview.safeShiftIds) {
          await writeChangeLog(
            txn,
            action: ChangeLogAction.deleteShift,
            shiftId: shiftId,
            reason:
                'Excepción de calendario: '
                '${exception.reason?.trim().isNotEmpty == true ? exception.reason!.trim() : 'sin ronda'}',
          );
          await txn.delete(
            'scheduled_shifts',
            where: 'id = ?',
            whereArgs: [shiftId],
          );
        }
        await txn.insert('schedule_exceptions', _exceptionMap(exception));

        AppLogger.create(
          'EXCEPTIONS',
          'Exception ${exception.id} removed ${preview.safeCount} shifts',
        );
        return Right(preview.safeCount);
      });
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

  Map<String, Object?> _exceptionMap(ScheduleExceptionEntity exception) {
    return {
      'id': exception.id,
      'date': _dateString(exception.date),
      'shift_template_id': exception.shiftTemplateId,
      'reason': exception.reason,
    };
  }

  Future<bool> _findDuplicate(
    DatabaseExecutor db,
    ScheduleExceptionEntity exception,
  ) async {
    final rows = await db.query(
      'schedule_exceptions',
      where: 'date = ?',
      whereArgs: [_dateString(exception.date)],
    );
    // A global exception and a template-specific exception for the same date
    // overlap. Reject either direction instead of relying on the operator.
    return rows.any(
      (row) =>
          exception.shiftTemplateId == null ||
          row['shift_template_id'] == null ||
          row['shift_template_id'] == exception.shiftTemplateId,
    );
  }

  String? _futureDateError(DateTime date) {
    final target = DateTime(date.year, date.month, date.day);
    final clock = now();
    final today = DateTime(clock.year, clock.month, clock.day);
    if (target.isAfter(today)) return null;
    return 'Las excepciones solo se pueden crear para fechas futuras. '
        'Para una fecha pasada o de hoy, audita o corrige los turnos.';
  }

  Future<ScheduleExceptionPreview> _preview(
    DatabaseExecutor db, {
    required DateTime date,
    String? shiftTemplateId,
  }) async {
    final dateError = _futureDateError(date);
    if (dateError != null) {
      return ScheduleExceptionPreview(
        safeShiftIds: const [],
        blockedCount: 1,
        blockedReason: dateError,
      );
    }

    final where = StringBuffer('s.date = ?');
    final args = <Object?>[_dateString(date)];
    if (shiftTemplateId != null) {
      where.write(' AND s.shift_template_id = ?');
      args.add(shiftTemplateId);
    }

    final rows = await db.rawQuery('''
      SELECT s.id, s.status,
             (SELECT COUNT(*) FROM balance_ledger_records l
               WHERE l.scheduled_shift_id = s.id) AS ledger_count,
             (SELECT COUNT(*) FROM shift_assignments a
               WHERE a.scheduled_shift_id = s.id
                 AND a.attendance_status != 'PENDIENTE') AS decided_count
      FROM scheduled_shifts s
      WHERE $where
    ''', args);

    final safe = <String>[];
    final blocked = <String>[];
    for (final row in rows) {
      final isSafe =
          row['status'] != 'AUDITADO' &&
          (row['ledger_count'] as int) == 0 &&
          (row['decided_count'] as int) == 0;
      if (isSafe) {
        safe.add(row['id'] as String);
      } else {
        blocked.add(row['id'] as String);
      }
    }

    return ScheduleExceptionPreview(
      safeShiftIds: safe,
      blockedCount: blocked.length,
      blockedReason: blocked.isEmpty
          ? null
          : 'No se puede marcar esta fecha como “sin ronda”: hay '
                '${blocked.length} turno(s) auditado(s), con asistencia '
                'registrada o con movimientos de puntos. Elimínalos o '
                'corrígelos primero.',
    );
  }

  String _dateString(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
