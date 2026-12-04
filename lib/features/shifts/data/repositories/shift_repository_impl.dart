import 'package:dartz/dartz.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import 'package:rondon/core/error/failures.dart';
import 'package:rondon/core/utils/app_logger.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/neighbors/domain/repositories/neighbor_repository.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_repository.dart';

class ShiftRepositoryImpl implements IShiftRepository {
  final AppDatabase appDatabase;

  ShiftRepositoryImpl({required this.appDatabase});

  @override
  Future<Either<Failure, List<ScheduledShiftEntity>>> getShiftsByDateRange(
    DateTime start,
    DateTime end,
  ) async {
    try {
      final db = await appDatabase.database;
      final startStr = start.toIso8601String().split('T')[0];
      final endStr = end.toIso8601String().split('T')[0];

      AppLogger.read('SHIFTS', 'Fetching shifts between $startStr and $endStr');

      final shiftsResult = await db.query(
        'scheduled_shifts',
        where: 'date BETWEEN ? AND ?',
        whereArgs: [startStr, endStr],
        orderBy: 'date ASC',
      );

      List<ScheduledShiftEntity> shifts = [];
      for (var shiftMap in shiftsResult) {
        final assignments = await _getAssignmentsForShift(
          db,
          shiftMap['id'] as String,
        );
        final template = await _getTemplateById(
          db,
          shiftMap['shift_template_id'] as String,
        );
        shifts.add(
          ScheduledShiftEntity.fromMap(
            shiftMap,
            template: template,
            assignments: assignments,
          ),
        );
      }

      return Right(shifts);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, ScheduledShiftEntity?>> getShiftById(String id) async {
    try {
      final db = await appDatabase.database;
      AppLogger.read('SHIFTS', 'Fetching shift by ID: $id');
      final result = await db.query(
        'scheduled_shifts',
        where: 'id = ?',
        whereArgs: [id],
      );

      if (result.isEmpty) return const Right(null);

      final assignments = await _getAssignmentsForShift(db, id);
      final template = await _getTemplateById(
        db,
        result.first['shift_template_id'] as String,
      );
      return Right(
        ScheduledShiftEntity.fromMap(
          result.first,
          template: template,
          assignments: assignments,
        ),
      );
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> saveGeneratedShifts(
    List<ScheduledShiftEntity> shifts,
  ) async {
    try {
      final db = await appDatabase.database;
      AppLogger.create('SHIFTS', 'Saving ${shifts.length} generated shifts');
      await db.transaction((txn) async {
        for (var shift in shifts) {
          await txn.insert('scheduled_shifts', shift.toMap());
          for (var assignment in shift.assignments) {
            await txn.insert('shift_assignments', assignment.toMap());
          }
        }
      });
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> executeSubstitution({
    required String shiftId,
    required String originalNeighborId,
    required String? substituteNeighborId,
    required OperationalProfile effectiveProfile,
  }) async {
    try {
      final db = await appDatabase.database;
      final shiftRows = await db.query(
        'scheduled_shifts',
        where: 'id = ?',
        whereArgs: [shiftId],
      );
      if (shiftRows.isEmpty) {
        return const Left(ValidationFailure('Turno no encontrado'));
      }
      if (shiftRows.first['status'] == ShiftStatus.auditado.value) {
        return const Left(
          ValidationFailure('Un turno auditado ya no se puede replanificar'),
        );
      }

      final originalRows = await db.query(
        'shift_assignments',
        where: 'scheduled_shift_id = ? AND neighbor_id = ?',
        whereArgs: [shiftId, originalNeighborId],
      );
      if (originalRows.isEmpty) {
        return const Left(
          ValidationFailure('El vecino no participa en este turno'),
        );
      }
      if (originalRows.first['attendance_status'] ==
          AttendanceStatus.falta.value) {
        return const Left(
          ValidationFailure(
            'El vecino ya está marcado como ausente en este turno',
          ),
        );
      }

      OperationalProfile? substituteProfile;
      if (substituteNeighborId != null) {
        if (substituteNeighborId == originalNeighborId) {
          return const Left(
            ValidationFailure('El sustituto no puede ser el mismo vecino'),
          );
        }
        final substituteRows = await db.query(
          'neighbors',
          where: 'id = ?',
          whereArgs: [substituteNeighborId],
        );
        if (substituteRows.isEmpty) {
          return const Left(ValidationFailure('El sustituto no existe'));
        }
        final alreadyAssigned = await db.query(
          'shift_assignments',
          where: 'scheduled_shift_id = ? AND neighbor_id = ?',
          whereArgs: [shiftId, substituteNeighborId],
        );
        if (alreadyAssigned.isNotEmpty) {
          return const Left(
            ValidationFailure('El sustituto ya está asignado a este turno'),
          );
        }

        final templateRows = await db.query(
          'shift_templates',
          where: 'id = ?',
          whereArgs: [shiftRows.first['shift_template_id']],
        );
        if (templateRows.isEmpty) {
          return const Left(
            ValidationFailure('La plantilla del turno no existe'),
          );
        }
        final substitute = substituteRows.first;
        if ((substitute['is_active'] as int) != 1) {
          return const Left(ValidationFailure('El sustituto está inactivo'));
        }
        final template = templateRows.first;
        final isWoman = substitute['gender'] == Gender.female.value;
        if (template['allowed_gender'] ==
                AllowedGenderPolicy.femaleOnly.value &&
            !isWoman) {
          return const Left(
            ValidationFailure('Este turno es solo para mujeres'),
          );
        }

        final settingsRows = await db.query(
          'app_settings',
          where: 'key = ?',
          whereArgs: ['min_days_between_shifts'],
        );
        final minDays = settingsRows.isEmpty
            ? 3
            : (int.tryParse(settingsRows.first['value'] as String) ?? 3);
        final restCheck = await hasShiftWithinRestWindow(
          substituteNeighborId,
          DateTime.parse(shiftRows.first['date'] as String),
          minDays,
        );
        if (restCheck.isLeft()) {
          return Left(
            restCheck.fold(
              (failure) => failure,
              (_) => const DatabaseFailure('Error de descanso'),
            ),
          );
        }
        if (restCheck.getOrElse(() => false)) {
          return Left(
            RestPeriodViolationFailure(minDaysRequired: minDays, actualDays: 0),
          );
        }

        substituteProfile = _effectiveProfile(substitute, template);
      } else {
        final allowRows = await db.query(
          'app_settings',
          where: 'key = ?',
          whereArgs: ['allow_under_quota'],
        );
        final allowUnderQuota =
            allowRows.isNotEmpty && allowRows.first['value'] == '1';
        if (!allowUnderQuota) return const Left(UnderQuotaNotAllowedFailure());
      }

      AppLogger.update('SHIFTS', 'Executing substitution in shift $shiftId');
      await db.transaction((txn) async {
        final alreadyImpacted =
            (originalRows.first['balance_impacted'] as int) == 1;

        await txn.update(
          'shift_assignments',
          {
            'attendance_status': AttendanceStatus.falta.value,
            'balance_impacted': 1,
          },
          where: 'scheduled_shift_id = ? AND neighbor_id = ?',
          whereArgs: [shiftId, originalNeighborId],
        );

        if (!alreadyImpacted) {
          AppLogger.create(
            'LEDGER',
            'Penalizing original neighbor $originalNeighborId due to substitution',
          );
          await txn.insert('balance_ledger_records', {
            'id': const Uuid().v4(),
            'neighbor_id': originalNeighborId,
            'scheduled_shift_id': shiftId,
            'delta': -1,
            'reason': 'INASISTENCIA',
          });
        }

        if (substituteNeighborId != null) {
          AppLogger.create(
            'SHIFTS',
            'Assigning substitute $substituteNeighborId to shift $shiftId',
          );
          final newAssignment = ShiftAssignmentEntity(
            id: const Uuid().v4(),
            scheduledShiftId: shiftId,
            neighborId: substituteNeighborId,
            isSubstitute: true,
            substituteForNeighborId: originalNeighborId,
            attendanceStatus: AttendanceStatus.pendiente,
            effectiveOperationalProfile: substituteProfile ?? effectiveProfile,
            balanceImpacted: false,
          );
          await txn.insert('shift_assignments', newAssignment.toMap());
        }

        final status = await _coverageStatus(txn, shiftId);
        await txn.update(
          'scheduled_shifts',
          {'status': status},
          where: 'id = ?',
          whereArgs: [shiftId],
        );
      });
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> auditShiftAttendance({
    required String shiftId,
    required Map<String, AttendanceStatus> attendanceMap,
    String? notes,
  }) async {
    try {
      final db = await appDatabase.database;
      final shiftRows = await db.query(
        'scheduled_shifts',
        where: 'id = ?',
        whereArgs: [shiftId],
      );
      if (shiftRows.isEmpty) {
        return const Left(ValidationFailure('Turno no encontrado'));
      }
      // Auditing is terminal. Repeating the same action keeps the same result.
      if (shiftRows.first['status'] == ShiftStatus.auditado.value) {
        return const Right(null);
      }
      final shiftDate = DateTime.parse(shiftRows.first['date'] as String);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      if (shiftDate.isAfter(today)) {
        return const Left(
          ValidationFailure('No se puede auditar una guardia futura'),
        );
      }

      AppLogger.update('SHIFTS', 'Auditing attendance for shift $shiftId');
      await db.transaction((txn) async {
        for (final entry in attendanceMap.entries) {
          final neighborId = entry.key;
          final status = entry.value;
          if (status == AttendanceStatus.pendiente) continue;

          final assignmentResult = await txn.query(
            'shift_assignments',
            where: 'scheduled_shift_id = ? AND neighbor_id = ?',
            whereArgs: [shiftId, neighborId],
          );

          if (assignmentResult.isEmpty) continue;

          final assignment = assignmentResult.first;
          final isAlreadyImpacted =
              (assignment['balance_impacted'] as int) == 1;
          final isSubstitute = (assignment['is_substitute'] as int) == 1;

          if (status == AttendanceStatus.presente &&
              isSubstitute &&
              !isAlreadyImpacted) {
            final neighborResult = await txn.query(
              'neighbors',
              columns: ['balance'],
              where: 'id = ?',
              whereArgs: [neighborId],
            );
            if (neighborResult.isNotEmpty) {
              final currentBalance = neighborResult.first['balance'] as int;
              final reason = currentBalance < 0
                  ? LedgerReason.recuperacionDeuda.value
                  : LedgerReason.coberturaVoluntaria.value;

              AppLogger.create(
                'LEDGER',
                'Rewarding substitute $neighborId (Reason: $reason)',
              );
              await txn.insert('balance_ledger_records', {
                'id': const Uuid().v4(),
                'neighbor_id': neighborId,
                'scheduled_shift_id': shiftId,
                'delta': 1,
                'reason': reason,
              });
            }
          } else if (status == AttendanceStatus.falta && !isAlreadyImpacted) {
            AppLogger.create('LEDGER', 'Penalizing absence for $neighborId');
            await txn.insert('balance_ledger_records', {
              'id': const Uuid().v4(),
              'neighbor_id': neighborId,
              'scheduled_shift_id': shiftId,
              'delta': -1,
              'reason': LedgerReason.inasistencia.value,
            });
          }

          await txn.update(
            'shift_assignments',
            {'attendance_status': status.value, 'balance_impacted': 1},
            where: 'scheduled_shift_id = ? AND neighbor_id = ?',
            whereArgs: [shiftId, neighborId],
          );
        }

        final values = <String, Object?>{'status': ShiftStatus.auditado.value};
        if (notes != null) values['notes'] = notes;
        await txn.update(
          'scheduled_shifts',
          values,
          where: 'id = ?',
          whereArgs: [shiftId],
        );
      });
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  OperationalProfile _effectiveProfile(
    Map<String, Object?> neighbor,
    Map<String, Object?> template,
  ) {
    final isWoman = neighbor['gender'] == Gender.female.value;
    final isMaleOnly =
        template['allowed_gender'] == AllowedGenderPolicy.maleOnly.value;
    if (isWoman && isMaleOnly) return OperationalProfile.support;
    return OperationalProfile.fromString(
      neighbor['operational_profile'] as String,
    );
  }

  Future<String> _coverageStatus(DatabaseExecutor db, String shiftId) async {
    final shiftRows = await db.query(
      'scheduled_shifts',
      columns: ['shift_template_id'],
      where: 'id = ?',
      whereArgs: [shiftId],
    );
    if (shiftRows.isEmpty) return ShiftStatus.deficitOperativo.value;

    final templateRows = await db.query(
      'shift_templates',
      where: 'id = ?',
      whereArgs: [shiftRows.first['shift_template_id']],
    );
    if (templateRows.isEmpty) return ShiftStatus.deficitOperativo.value;

    final template = templateRows.first;
    final assignments = await db.query(
      'shift_assignments',
      columns: ['attendance_status', 'effective_operational_profile'],
      where: 'scheduled_shift_id = ?',
      whereArgs: [shiftId],
    );
    final effective = assignments
        .where((a) => a['attendance_status'] != AttendanceStatus.falta.value)
        .toList();
    final activeCount = effective
        .where(
          (a) =>
              a['effective_operational_profile'] ==
              OperationalProfile.active.value,
        )
        .length;
    final quota = template['target_quota'] as int;
    final minActive = template['min_active_profiles'] as int;

    final isCovered = effective.length >= quota && activeCount >= minActive;
    return isCovered
        ? ShiftStatus.replanificado.value
        : ShiftStatus.deficitOperativo.value;
  }

  @override
  Future<Either<Failure, DateTime?>> getLastAssignedShiftDate(
    String neighborId,
    DateTime onOrBefore,
  ) async {
    try {
      final db = await appDatabase.database;
      final dateStr = onOrBefore.toIso8601String().split('T')[0];

      final result = await db.rawQuery(
        '''
        SELECT s.date 
        FROM scheduled_shifts s
        JOIN shift_assignments a ON s.id = a.scheduled_shift_id
        WHERE a.neighbor_id = ? 
          AND a.attendance_status != 'FALTA'
          AND s.date <= ?
        ORDER BY s.date DESC
        LIMIT 1
      ''',
        [neighborId, dateStr],
      );

      if (result.isNotEmpty) {
        return Right(DateTime.parse(result.first['date'] as String));
      }
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, bool>> hasShiftWithinRestWindow(
    String neighborId,
    DateTime targetDate,
    int minDays,
  ) async {
    try {
      final db = await appDatabase.database;
      final dateStr = targetDate.toIso8601String().split('T')[0];
      final result = await db.rawQuery(
        '''
        SELECT 1
        FROM scheduled_shifts s
        JOIN shift_assignments a ON s.id = a.scheduled_shift_id
        WHERE a.neighbor_id = ?
          AND a.attendance_status != 'FALTA'
          AND ABS(julianday(s.date) - julianday(?)) <= ?
        LIMIT 1
      ''',
        [neighborId, dateStr, minDays],
      );
      return Right(result.isNotEmpty);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  // Helpers
  Future<List<ShiftAssignmentEntity>> _getAssignmentsForShift(
    Database db,
    String shiftId,
  ) async {
    final result = await db.rawQuery(
      '''
      SELECT a.*, n.full_name, n.phone, n.gender, n.operational_profile, n.balance, n.is_active, n.notes as neighbor_notes
      FROM shift_assignments a
      JOIN neighbors n ON a.neighbor_id = n.id
      WHERE a.scheduled_shift_id = ?
    ''',
      [shiftId],
    );

    return result.map((map) {
      final neighbor = NeighborEntity.fromMap({
        'id': map['neighbor_id'],
        'full_name': map['full_name'],
        'phone': map['phone'],
        'gender': map['gender'],
        'operational_profile': map['operational_profile'],
        'balance': map['balance'],
        'is_active': map['is_active'],
        'notes': map['neighbor_notes'],
      });
      return ShiftAssignmentEntity.fromMap(map, neighbor: neighbor);
    }).toList();
  }

  Future<ShiftTemplateEntity?> _getTemplateById(Database db, String id) async {
    final result = await db.query(
      'shift_templates',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (result.isNotEmpty) return ShiftTemplateEntity.fromMap(result.first);
    return null;
  }
}
