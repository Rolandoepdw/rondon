import 'package:dartz/dartz.dart';
import 'package:uuid/uuid.dart';
import 'package:rondon/core/error/failures.dart';
import 'package:rondon/core/utils/app_logger.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/neighbors/domain/entities/balance_ledger_record.dart';
import 'package:rondon/features/neighbors/domain/repositories/neighbor_repository.dart';
import 'package:rondon/features/shifts/data/repositories/change_log_writer.dart';
import 'package:rondon/features/shifts/data/repositories/shift_coverage.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_change_log_entry.dart';

class NeighborRepositoryImpl implements INeighborRepository {
  final AppDatabase appDatabase;
  final DateTime Function() now;

  NeighborRepositoryImpl({required this.appDatabase, DateTime Function()? now})
    : now = now ?? DateTime.now;

  @override
  Future<Either<Failure, List<NeighborEntity>>> getAllNeighbors({
    bool onlyActive = true,
  }) async {
    try {
      final db = await appDatabase.database;
      AppLogger.read(
        'NEIGHBORS',
        'Fetching all neighbors (onlyActive: $onlyActive)',
      );
      final result = await db.query(
        'neighbors',
        where: onlyActive ? 'is_active = 1' : null,
        orderBy: 'full_name ASC',
      );
      final neighbors = result
          .map((map) => NeighborEntity.fromMap(map))
          .toList();
      return Right(neighbors);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, NeighborEntity?>> getNeighborById(String id) async {
    try {
      final db = await appDatabase.database;
      AppLogger.read('NEIGHBORS', 'Fetching neighbor by ID: $id');
      final result = await db.query(
        'neighbors',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (result.isNotEmpty) {
        return Right(NeighborEntity.fromMap(result.first));
      }
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> createNeighbor(NeighborEntity neighbor) async {
    try {
      final db = await appDatabase.database;
      AppLogger.create('NEIGHBORS', 'Creating neighbor: ${neighbor.fullName}');
      await db.insert('neighbors', neighbor.toMap());
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> updateNeighbor(NeighborEntity neighbor) async {
    try {
      final db = await appDatabase.database;
      AppLogger.update('NEIGHBORS', 'Updating neighbor ID: ${neighbor.id}');
      // Balance is owned by the ledger triggers. Never write it from a form
      // entity that may be stale.
      final values = neighbor.toMap()..remove('balance');
      await db.update(
        'neighbors',
        values,
        where: 'id = ?',
        whereArgs: [neighbor.id],
      );
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> setNeighborActive(
    String id,
    bool isActive,
  ) async {
    try {
      final db = await appDatabase.database;
      return await db.transaction<Either<Failure, void>>((txn) async {
        if (!isActive) {
          final rows = await txn.rawQuery(
            '''
            SELECT s.id AS shift_id, a.attendance_status
            FROM scheduled_shifts s
            JOIN shift_assignments a ON a.scheduled_shift_id = s.id
            WHERE a.neighbor_id = ? AND s.date >= ?
            ORDER BY s.date ASC
          ''',
            [id, _dateString(now())],
          );
          final decided = rows.where(
            (row) => row['attendance_status'] != 'PENDIENTE',
          );
          if (decided.isNotEmpty) {
            return const Left(
              ValidationFailure(
                'El vecino tiene asistencia registrada en un turno futuro. '
                'Regulariza ese turno antes de darle de baja.',
              ),
            );
          }

          for (final row in rows) {
            final shiftId = row['shift_id'] as String;
            await writeChangeLog(
              txn,
              action: ChangeLogAction.remove,
              shiftId: shiftId,
              neighborId: id,
              reason: 'Baja del vecino',
            );
            await txn.delete(
              'shift_assignments',
              where: 'scheduled_shift_id = ? AND neighbor_id = ?',
              whereArgs: [shiftId, id],
            );
            final status = await calculateCoverageStatus(txn, shiftId);
            await txn.update(
              'scheduled_shifts',
              {'status': status},
              where: 'id = ?',
              whereArgs: [shiftId],
            );
          }
        }

        AppLogger.update('NEIGHBORS', 'Setting neighbor $id active=$isActive');
        await txn.update(
          'neighbors',
          {'is_active': isActive ? 1 : 0},
          where: 'id = ?',
          whereArgs: [id],
        );
        return const Right(null);
      });
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, int>> countFutureAssignments(String neighborId) async {
    try {
      final db = await appDatabase.database;
      final rows = await db.rawQuery(
        '''
        SELECT COUNT(*) AS total
        FROM scheduled_shifts s
        JOIN shift_assignments a ON a.scheduled_shift_id = s.id
        WHERE a.neighbor_id = ? AND s.date >= ?
      ''',
        [neighborId, _dateString(now())],
      );
      return Right(rows.first['total'] as int);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> deleteNeighbor(String id) async {
    try {
      final db = await appDatabase.database;
      AppLogger.delete('NEIGHBORS', 'Deleting neighbor ID: $id');
      await db.delete('neighbors', where: 'id = ?', whereArgs: [id]);
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> updateBalance({
    required String neighborId,
    required int delta,
    required LedgerReason reason,
    String? shiftId,
    String? notes,
  }) async {
    try {
      final db = await appDatabase.database;
      AppLogger.create(
        'LEDGER',
        'Updating balance for neighbor $neighborId by $delta (Reason: ${reason.value})',
      );
      await db.transaction((txn) async {
        await txn.insert('balance_ledger_records', {
          'id': const Uuid().v4(),
          'neighbor_id': neighborId,
          'scheduled_shift_id': shiftId,
          'delta': delta,
          'reason': reason.value,
          'notes': notes,
        });
      });
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<BalanceLedgerRecordEntity>>> getLedgerHistory(
    String neighborId,
  ) async {
    try {
      final db = await appDatabase.database;
      AppLogger.read(
        'LEDGER',
        'Fetching ledger history for neighbor: $neighborId',
      );
      final results = await db.query(
        'balance_ledger_records',
        where: 'neighbor_id = ?',
        whereArgs: [neighborId],
        orderBy: 'created_at DESC',
      );
      final list = results
          .map(
            (map) => BalanceLedgerRecordEntity(
              id: map['id'] as String,
              neighborId: map['neighbor_id'] as String,
              scheduledShiftId: map['scheduled_shift_id'] as String?,
              delta: map['delta'] as int,
              reason: LedgerReason.fromString(map['reason'] as String),
              notes: map['notes'] as String?,
              createdAt: _parseStoredUtcDate(map['created_at'] as String),
            ),
          )
          .toList();
      return Right(list);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  DateTime _parseStoredUtcDate(String raw) {
    final normalized = raw.contains('T') ? raw : raw.replaceFirst(' ', 'T');
    final withZone = normalized.endsWith('Z') ? normalized : '${normalized}Z';
    return DateTime.parse(withZone).toLocal();
  }

  String _dateString(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
