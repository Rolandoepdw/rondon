import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import 'package:rondon/core/error/failures.dart';
import 'package:rondon/core/utils/app_logger.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/neighbors/domain/repositories/neighbor_repository.dart';
import 'package:rondon/features/shifts/domain/entities/assignment_change.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_change_log_entry.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_repository.dart';
import 'package:rondon/features/shifts/data/repositories/change_log_writer.dart';
import 'package:rondon/features/shifts/data/repositories/shift_coverage.dart';

class ShiftRepositoryImpl implements IShiftRepository {
  final AppDatabase appDatabase;
  final DateTime Function() now;

  ShiftRepositoryImpl({required this.appDatabase, DateTime Function()? now})
    : now = now ?? DateTime.now;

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
        orderBy: 'date ASC, shift_template_id ASC',
      );
      return Right(await _hydrateShifts(db, shiftsResult));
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
      final shifts = await _hydrateShifts(db, result);
      return Right(shifts.first);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, PendingAuditPage>> getPendingAudits({
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final db = await appDatabase.database;
      final clock = now();
      final today = _dateOnly(clock);
      // Only non-audited shifts can be pending. Today is included because a
      // shift that started today may already have ended.
      final rows = await db.rawQuery(
        '''
        SELECT s.id, s.date,
               COALESCE(s.start_time, t.start_time) AS start_time,
               COALESCE(s.end_time, t.end_time) AS end_time
        FROM scheduled_shifts s
        LEFT JOIN shift_templates t ON t.id = s.shift_template_id
        WHERE s.status != ? AND s.date <= ?
        ORDER BY s.date DESC
      ''',
        [ShiftStatus.auditado.value, _dateString(today)],
      );

      final pendingIds = <String>[];
      for (final row in rows) {
        if (_hasEndedAt(
          row['date'] as String,
          row['start_time'] as String?,
          row['end_time'] as String?,
          clock,
        )) {
          pendingIds.add(row['id'] as String);
        }
      }

      final pageIds = pendingIds.skip(offset).take(limit).toList();
      final page = pageIds.isEmpty
          ? <ScheduledShiftEntity>[]
          : await _getShiftsByIds(db, pageIds);
      final byId = {for (final shift in page) shift.id: shift};
      return Right(
        PendingAuditPage(
          shifts: [
            for (final id in pageIds)
              if (byId[id] != null) byId[id]!,
          ],
          total: pendingIds.length,
        ),
      );
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  Future<List<ScheduledShiftEntity>> _getShiftsByIds(
    Database db,
    List<String> ids,
  ) async {
    if (ids.isEmpty) return const [];
    final placeholders = List.filled(ids.length, '?').join(', ');
    final rows = await db.query(
      'scheduled_shifts',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
    return _hydrateShifts(db, rows);
  }

  Future<List<ScheduledShiftEntity>> _hydrateShifts(
    Database db,
    List<Map<String, Object?>> shiftRows,
  ) async {
    if (shiftRows.isEmpty) return const [];

    final ids = shiftRows.map((row) => row['id'] as String).toList();
    final templateIds = shiftRows
        .map((row) => row['shift_template_id'] as String)
        .toSet()
        .toList();
    final idPlaceholders = List.filled(ids.length, '?').join(', ');
    final templatePlaceholders = List.filled(
      templateIds.length,
      '?',
    ).join(', ');

    final assignmentsRows = await db.rawQuery('''
      SELECT a.*, n.full_name, n.phone, n.gender, n.operational_profile,
             n.balance, n.is_active, n.notes as neighbor_notes
      FROM shift_assignments a
      JOIN neighbors n ON a.neighbor_id = n.id
      WHERE a.scheduled_shift_id IN ($idPlaceholders)
      ORDER BY n.full_name COLLATE NOCASE
    ''', ids);
    final assignmentsByShift = <String, List<ShiftAssignmentEntity>>{};
    for (final row in assignmentsRows) {
      final neighbor = NeighborEntity.fromMap({
        'id': row['neighbor_id'],
        'full_name': row['full_name'],
        'phone': row['phone'],
        'gender': row['gender'],
        'operational_profile': row['operational_profile'],
        'balance': row['balance'],
        'is_active': row['is_active'],
        'notes': row['neighbor_notes'],
      });
      final assignment = ShiftAssignmentEntity.fromMap(row, neighbor: neighbor);
      assignmentsByShift
          .putIfAbsent(assignment.scheduledShiftId, () => [])
          .add(assignment);
    }

    final templatesRows = await db.query(
      'shift_templates',
      where: 'id IN ($templatePlaceholders)',
      whereArgs: templateIds,
    );
    final templatesById = {
      for (final row in templatesRows)
        row['id'] as String: ShiftTemplateEntity.fromMap(row),
    };

    return shiftRows.map((row) {
      return ScheduledShiftEntity.fromMap(
        row,
        template: _templateSnapshot(row, templatesById),
        assignments: assignmentsByShift[row['id'] as String] ?? const [],
      );
    }).toList();
  }

  ShiftTemplateEntity? _templateSnapshot(
    Map<String, Object?> shift,
    Map<String, ShiftTemplateEntity> templatesById,
  ) {
    final name = shift['template_name'] as String?;
    final startTime = shift['start_time'] as String?;
    final endTime = shift['end_time'] as String?;
    final quota = shift['target_quota'] as int?;
    final minActive = shift['min_active_profiles'] as int?;
    final gender = shift['allowed_gender'] as String?;
    if (name == null ||
        startTime == null ||
        endTime == null ||
        quota == null ||
        minActive == null ||
        gender == null) {
      return templatesById[shift['shift_template_id'] as String];
    }
    return ShiftTemplateEntity(
      id: shift['shift_template_id'] as String,
      name: name,
      startTime: startTime,
      endTime: endTime,
      allowedGender: AllowedGenderPolicy.fromString(gender),
      targetQuota: quota,
      minActiveProfiles: minActive,
      displayOrder: (shift['display_order'] as int?) ?? 0,
      isActive: true,
    );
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
      final shift = await _loadShiftContext(db, shiftId);
      if (shift == null) {
        return const Left(ValidationFailure('Turno no encontrado'));
      }
      if (shift.isAudited) {
        return const Left(
          ValidationFailure('Un turno auditado ya no se puede replanificar'),
        );
      }
      final today = _dateOnly(now());
      if (!shift.canBePlannedAt(now())) {
        return const Left(
          ValidationFailure(
            'El turno ya comenzó o terminó. Solo se puede auditar; '
            'no se puede replanificar.',
          ),
        );
      }
      if (shift.date.isBefore(today)) {
        return const Left(
          ValidationFailure(
            'Los turnos pasados deben auditarse; no se pueden replanificar.',
          ),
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
      if ((originalRows.first['is_substitute'] as int? ?? 0) == 1) {
        return const Left(
          ValidationFailure(
            'No se puede sustituir a un refuerzo. Regulariza primero la sustitución.',
          ),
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

      final settingsRows = await db.query(
        'app_settings',
        where: 'key IN (?, ?)',
        whereArgs: ['min_days_between_shifts', 'allow_under_quota'],
      );
      final settings = {
        for (final row in settingsRows)
          row['key'] as String: row['value'] as String,
      };
      final minDaysSetting =
          int.tryParse(settings['min_days_between_shifts'] ?? '') ?? 3;
      final minDays = minDaysSetting < 1 ? 1 : minDaysSetting;
      final allowUnderQuota = settings['allow_under_quota'] == '1';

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

        final substitute = substituteRows.first;
        if ((substitute['is_active'] as int) != 1) {
          return const Left(ValidationFailure('El sustituto está inactivo'));
        }
        final isWoman = substitute['gender'] == Gender.female.value;
        if (shift.allowedGender == AllowedGenderPolicy.femaleOnly && !isWoman) {
          return const Left(
            ValidationFailure('Este turno es solo para mujeres'),
          );
        }

        final restCheck = await hasShiftWithinRestWindow(
          substituteNeighborId,
          shift.date,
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

        substituteProfile = _effectiveProfile(substitute, shift.templateMap);
      }

      final currentAssignments = await _loadAssignmentSnapshots(db, shiftId);
      final resultingAssignments = currentAssignments
          .where((assignment) => assignment.neighborId != originalNeighborId)
          .toList();
      if (substituteNeighborId != null) {
        resultingAssignments.add(
          _AssignmentSnapshot.virtual(
            neighborId: substituteNeighborId,
            effectiveProfile: substituteProfile ?? effectiveProfile,
          ),
        );
      }
      final effectiveCount = resultingAssignments
          .where((a) => !a.isAbsent)
          .length;
      final activeCount = resultingAssignments
          .where(
            (a) =>
                !a.isAbsent && a.effectiveProfile == OperationalProfile.active,
          )
          .length;
      if (!allowUnderQuota &&
          (effectiveCount < shift.targetQuota ||
              activeCount < shift.minActiveProfiles)) {
        return const Left(UnderQuotaNotAllowedFailure());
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

        await writeChangeLog(
          txn,
          action: ChangeLogAction.replace,
          shiftId: shiftId,
          neighborId: originalNeighborId,
          targetNeighborId: substituteNeighborId,
        );

        final status = await calculateCoverageStatus(txn, shiftId);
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
      final shift = await _loadShiftContext(db, shiftId);
      if (shift == null) {
        return const Left(ValidationFailure('Turno no encontrado'));
      }
      // Auditing is terminal. Repeating the same action keeps the same result.
      if (shift.isAudited) return const Right(null);

      final clock = now();
      if (!shift.hasEnded(clock)) {
        return const Left(
          ValidationFailure(
            'Solo se puede auditar una guardia después de que termine.',
          ),
        );
      }

      AppLogger.update('SHIFTS', 'Auditing attendance for shift $shiftId');
      final failure = await db.transaction<Failure?>((txn) async {
        final assignments = await txn.query(
          'shift_assignments',
          where: 'scheduled_shift_id = ?',
          whereArgs: [shiftId],
        );
        final assignmentIds = assignments
            .map((assignment) => assignment['neighbor_id'] as String)
            .toSet();

        for (final assignment in assignments) {
          final neighborId = assignment['neighbor_id'] as String;
          final decision = attendanceMap[neighborId];
          if (decision == null || decision == AttendanceStatus.pendiente) {
            return ValidationFailure(
              'Falta la decisión de asistencia de $neighborId. '
              'No se puede cerrar una auditoría parcial.',
            );
          }
        }
        for (final neighborId in attendanceMap.keys) {
          if (!assignmentIds.contains(neighborId)) {
            return ValidationFailure(
              'El mapa de auditoría incluye a $neighborId, que no pertenece al turno.',
            );
          }
        }

        for (final assignment in assignments) {
          final neighborId = assignment['neighbor_id'] as String;
          final newStatus = attendanceMap[neighborId]!;
          final currentStatus = AttendanceStatus.fromString(
            assignment['attendance_status'] as String,
          );
          final isAlreadyImpacted =
              (assignment['balance_impacted'] as int? ?? 0) == 1;
          final isSubstitute = (assignment['is_substitute'] as int? ?? 0) == 1;

          if (newStatus == AttendanceStatus.presente &&
              currentStatus == AttendanceStatus.falta &&
              isAlreadyImpacted) {
            await _insertLedgerCorrection(
              txn,
              neighborId: neighborId,
              shiftId: shiftId,
              delta: 1,
              notes: 'Reversión de ausencia al auditar',
            );
          } else if (newStatus == AttendanceStatus.falta &&
              currentStatus == AttendanceStatus.presente &&
              isAlreadyImpacted) {
            await _insertLedgerCorrection(
              txn,
              neighborId: neighborId,
              shiftId: shiftId,
              delta: -1,
              notes: 'Corrección de presencia al auditar',
            );
          } else if (newStatus == AttendanceStatus.presente &&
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
          } else if (newStatus == AttendanceStatus.falta &&
              !isAlreadyImpacted) {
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
            {'attendance_status': newStatus.value, 'balance_impacted': 1},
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
        return null;
      });
      if (failure != null) return Left(failure);
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  Future<void> _insertLedgerCorrection(
    DatabaseExecutor db, {
    required String neighborId,
    required String shiftId,
    required int delta,
    required String notes,
  }) async {
    await db.insert('balance_ledger_records', {
      'id': const Uuid().v4(),
      'neighbor_id': neighborId,
      'scheduled_shift_id': shiftId,
      'delta': delta,
      'reason': LedgerReason.ajusteManualAdmin.value,
      'notes': notes,
    });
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

  @override
  Future<Either<Failure, AssignmentChangeEvaluation>> evaluateAssignmentChange(
    AssignmentChangeRequest request,
  ) async {
    try {
      final db = await appDatabase.database;
      return Right(await _evaluateAssignmentChange(db, request));
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, AssignmentChangeResult>> changeAssignment(
    AssignmentChangeRequest request,
  ) async {
    try {
      final db = await appDatabase.database;
      final result = await db
          .transaction<Either<Failure, AssignmentChangeResult>>((txn) async {
            final evaluation = await _evaluateAssignmentChange(txn, request);
            if (evaluation.hasHardViolation) {
              return Right(
                AssignmentChangeResult(evaluation: evaluation, applied: false),
              );
            }
            if (evaluation.hasSoftViolation && !request.allowOverride) {
              return Right(
                AssignmentChangeResult(evaluation: evaluation, applied: false),
              );
            }
            if (evaluation.hasSoftViolation &&
                request.allowOverride &&
                (request.reason?.trim().isEmpty ?? true)) {
              final withReason = AssignmentChangeEvaluation(
                request: request,
                violations: [
                  ...evaluation.violations,
                  const RuleViolation.hard(
                    RuleViolationCode.reasonRequired,
                    'Escribe un motivo para aplicar la excepción.',
                  ),
                ],
              );
              return Right(
                AssignmentChangeResult(evaluation: withReason, applied: false),
              );
            }

            await _applyAssignmentChange(txn, request, evaluation);
            return Right(
              AssignmentChangeResult(evaluation: evaluation, applied: true),
            );
          });
      return result;
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> reopenShiftAudit({
    required String shiftId,
    required String reason,
  }) async {
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      return const Left(
        ValidationFailure('Escribe el motivo de la reapertura.'),
      );
    }
    try {
      final db = await appDatabase.database;
      return await db.transaction<Either<Failure, void>>((txn) async {
        final shift = await _loadShiftContext(txn, shiftId);
        if (shift == null) {
          return const Left(ValidationFailure('Turno no encontrado'));
        }
        if (!shift.isAudited) {
          return const Left(
            ValidationFailure('Solo se puede reabrir una auditoría cerrada.'),
          );
        }

        final assignments = await txn.query(
          'shift_assignments',
          where: 'scheduled_shift_id = ?',
          whereArgs: [shiftId],
        );
        AppLogger.update(
          'SHIFTS',
          'Reopening audit for shift $shiftId: $cleanReason',
        );

        for (final assignment in assignments) {
          final neighborId = assignment['neighbor_id'] as String;
          final netRows = await txn.rawQuery(
            '''
            SELECT COALESCE(SUM(delta), 0) AS net
            FROM balance_ledger_records
            WHERE scheduled_shift_id = ? AND neighbor_id = ?
          ''',
            [shiftId, neighborId],
          );
          final net = (netRows.first['net'] as num?)?.toInt() ?? 0;
          if (net != 0) {
            await txn.insert('balance_ledger_records', {
              'id': const Uuid().v4(),
              'neighbor_id': neighborId,
              'scheduled_shift_id': shiftId,
              'delta': -net,
              'reason': LedgerReason.ajusteManualAdmin.value,
              'notes': 'Reversión por reapertura de auditoría: $cleanReason',
            });
          }
          await txn.update(
            'shift_assignments',
            {
              'attendance_status': AttendanceStatus.pendiente.value,
              'balance_impacted': 0,
            },
            where: 'scheduled_shift_id = ? AND neighbor_id = ?',
            whereArgs: [shiftId, neighborId],
          );
        }

        final status = await calculateCoverageStatus(txn, shiftId);
        await txn.update(
          'scheduled_shifts',
          {'status': status},
          where: 'id = ?',
          whereArgs: [shiftId],
        );

        await writeChangeLog(
          txn,
          action: ChangeLogAction.reopenAudit,
          shiftId: shiftId,
          reason: cleanReason,
        );
        return const Right(null);
      });
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> deleteShift(
    String shiftId, {
    String? reason,
  }) async {
    try {
      final db = await appDatabase.database;
      return await db.transaction<Either<Failure, void>>((txn) async {
        final shift = await _loadShiftContext(txn, shiftId);
        if (shift == null) {
          return const Left(ValidationFailure('Turno no encontrado'));
        }
        if (shift.isAudited) {
          return const Left(
            ValidationFailure(
              'No se puede eliminar un turno auditado. Reabre la auditoría '
              'primero si necesitas corregirlo.',
            ),
          );
        }
        if (!shift.canBePlannedAt(now())) {
          return const Left(
            ValidationFailure(
              'Solo se pueden eliminar turnos que todavía no hayan comenzado. '
              'Si ya ocurrió, audítalo o reabre su auditoría.',
            ),
          );
        }
        final decidedAssignments = await txn.query(
          'shift_assignments',
          columns: ['id'],
          where: 'scheduled_shift_id = ? AND attendance_status != ?',
          whereArgs: [shiftId, AttendanceStatus.pendiente.value],
          limit: 1,
        );
        if (decidedAssignments.isNotEmpty) {
          return const Left(
            ValidationFailure(
              'El turno ya tiene asistencia registrada. No se puede eliminar '
              'sin perder esa decisión.',
            ),
          );
        }
        final ledgerRows = await txn.query(
          'balance_ledger_records',
          columns: ['id'],
          where: 'scheduled_shift_id = ?',
          whereArgs: [shiftId],
          limit: 1,
        );
        if (ledgerRows.isNotEmpty) {
          return const Left(
            ValidationFailure(
              'El turno tiene movimientos de puntos. No se puede eliminar '
              'sin destruir el historial contable.',
            ),
          );
        }

        AppLogger.delete('SHIFTS', 'Deleting shift $shiftId');
        await writeChangeLog(
          txn,
          action: ChangeLogAction.deleteShift,
          shiftId: shiftId,
          reason: reason ?? 'Eliminación manual',
        );
        await txn.delete(
          'scheduled_shifts',
          where: 'id = ?',
          whereArgs: [shiftId],
        );
        return const Right(null);
      });
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  static const _changeLogFrom = '''
    FROM schedule_change_log l
    LEFT JOIN scheduled_shifts s ON s.id = l.shift_id
    LEFT JOIN shift_templates t ON t.id = s.shift_template_id
    LEFT JOIN neighbors n ON n.id = l.neighbor_id
    LEFT JOIN scheduled_shifts ts ON ts.id = l.target_shift_id
    LEFT JOIN shift_templates tt ON tt.id = ts.shift_template_id
    LEFT JOIN neighbors tn ON tn.id = l.target_neighbor_id
  ''';

  static const _changeLogColumns = '''
    SELECT l.id, l.action, l.shift_id, l.neighbor_id,
           l.target_shift_id, l.target_neighbor_id, l.reason,
           l.violations, l.created_at,
           COALESCE(s.date, l.shift_date) AS shift_date,
           COALESCE(
             s.template_name, t.name, l.shift_template_name
           ) AS shift_template_name,
           n.full_name AS neighbor_name,
           COALESCE(ts.date, l.target_shift_date) AS target_shift_date,
           COALESCE(
             ts.template_name, tt.name, l.target_shift_template_name
           ) AS target_shift_template_name,
           tn.full_name AS target_neighbor_name
  ''';

  @override
  Future<Either<Failure, List<ScheduleChangeLogEntry>>> getChangeLog({
    String? shiftId,
    String? neighborId,
    DateTime? from,
    DateTime? to,
    String? action,
    String? search,
  }) async {
    try {
      final db = await appDatabase.database;
      final filter = _changeLogFilter(
        shiftId: shiftId,
        neighborId: neighborId,
        from: from,
        to: to,
        action: action,
        search: search,
      );
      final rows = await db.rawQuery(
        '$_changeLogColumns $_changeLogFrom ${filter.$1} '
        'ORDER BY l.created_at DESC, l.rowid DESC LIMIT 500',
        filter.$2,
      );
      return Right(rows.map(ScheduleChangeLogEntry.fromMap).toList());
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, ChangeLogPageResult>> getChangeLogPage({
    String? shiftId,
    String? neighborId,
    DateTime? from,
    DateTime? to,
    String? action,
    String? search,
    int limit = 100,
    int offset = 0,
  }) async {
    try {
      final db = await appDatabase.database;
      final filter = _changeLogFilter(
        shiftId: shiftId,
        neighborId: neighborId,
        from: from,
        to: to,
        action: action,
        search: search,
      );
      final countRows = await db.rawQuery(
        'SELECT COUNT(*) AS total $_changeLogFrom ${filter.$1}',
        filter.$2,
      );
      final total = (countRows.first['total'] as num?)?.toInt() ?? 0;
      final rows = await db.rawQuery(
        '$_changeLogColumns $_changeLogFrom ${filter.$1} '
        'ORDER BY l.created_at DESC, l.rowid DESC LIMIT ? OFFSET ?',
        [...filter.$2, limit, offset],
      );
      return Right(
        ChangeLogPageResult(
          entries: rows.map(ScheduleChangeLogEntry.fromMap).toList(),
          total: total,
        ),
      );
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }

  (String, List<Object?>) _changeLogFilter({
    String? shiftId,
    String? neighborId,
    DateTime? from,
    DateTime? to,
    String? action,
    String? search,
  }) {
    final where = <String>[];
    final args = <Object?>[];

    if (shiftId != null && shiftId.isNotEmpty) {
      where.add(
        '(l.shift_id = ? OR l.target_shift_id = ? '
        'OR l.shift_snapshot_id = ? OR l.target_shift_snapshot_id = ?)',
      );
      args.addAll([shiftId, shiftId, shiftId, shiftId]);
    }
    if (neighborId != null && neighborId.isNotEmpty) {
      where.add('(l.neighbor_id = ? OR l.target_neighbor_id = ?)');
      args.addAll([neighborId, neighborId]);
    }
    if (action != null && action.isNotEmpty) {
      where.add('l.action = ?');
      args.add(action);
    }
    if (from != null) {
      where.add("date(l.created_at, 'localtime') >= ?");
      args.add(_dateOnly(from).toIso8601String().split('T')[0]);
    }
    if (to != null) {
      where.add("date(l.created_at, 'localtime') <= ?");
      args.add(_dateOnly(to).toIso8601String().split('T')[0]);
    }
    final query = search?.trim();
    if (query != null && query.isNotEmpty) {
      final like = '%$query%';
      where.add(
        '(l.reason LIKE ? OR n.full_name LIKE ? OR tn.full_name LIKE ? '
        'OR COALESCE(s.template_name, t.name) LIKE ?)',
      );
      args.addAll([like, like, like, like]);
    }
    return (where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}', args);
  }

  Future<AssignmentChangeEvaluation> _evaluateAssignmentChange(
    DatabaseExecutor db,
    AssignmentChangeRequest request,
  ) async {
    final violations = <RuleViolation>[];
    final primary = await _loadShiftContext(db, request.shiftId);
    if (primary == null) {
      return AssignmentChangeEvaluation(
        request: request,
        violations: const [
          RuleViolation.hard(
            RuleViolationCode.shiftNotFound,
            'Turno no encontrado.',
          ),
        ],
      );
    }
    if (primary.isAudited) {
      return AssignmentChangeEvaluation(
        request: request,
        violations: const [
          RuleViolation.hard(
            RuleViolationCode.shiftAudited,
            'El turno ya está auditado. Reábrelo antes de cambiarlo.',
          ),
        ],
      );
    }
    final today = _dateOnly(now());
    if (!primary.canBePlannedAt(now())) {
      return AssignmentChangeEvaluation(
        request: request,
        violations: const [
          RuleViolation.hard(
            RuleViolationCode.pastShiftLocked,
            'El turno ya comenzó o terminó. Solo se puede auditar.',
          ),
        ],
      );
    }
    if (primary.date.isBefore(today)) {
      return AssignmentChangeEvaluation(
        request: request,
        violations: const [
          RuleViolation.hard(
            RuleViolationCode.pastShiftLocked,
            'Los turnos pasados deben auditarse; no se pueden replanificar.',
          ),
        ],
      );
    }

    _ShiftContext? target;
    if (request.targetShiftId != null) {
      target = await _loadShiftContext(db, request.targetShiftId!);
      if (target == null) {
        return AssignmentChangeEvaluation(
          request: request,
          violations: const [
            RuleViolation.hard(
              RuleViolationCode.shiftNotFound,
              'Turno destino no encontrado.',
            ),
          ],
        );
      }
      if (target.isAudited) {
        return AssignmentChangeEvaluation(
          request: request,
          violations: const [
            RuleViolation.hard(
              RuleViolationCode.shiftAudited,
              'El turno destino ya está auditado.',
            ),
          ],
        );
      }
      if (!target.canBePlannedAt(now())) {
        return AssignmentChangeEvaluation(
          request: request,
          violations: const [
            RuleViolation.hard(
              RuleViolationCode.pastShiftLocked,
              'El turno destino ya comenzó o terminó.',
            ),
          ],
        );
      }
      if (target.date.isBefore(today)) {
        return AssignmentChangeEvaluation(
          request: request,
          violations: const [
            RuleViolation.hard(
              RuleViolationCode.pastShiftLocked,
              'El turno destino es pasado y debe auditarse.',
            ),
          ],
        );
      }
    }

    final neighborRow = await _loadNeighborRow(db, request.neighborId);
    if (neighborRow == null) {
      return AssignmentChangeEvaluation(
        request: request,
        violations: const [
          RuleViolation.hard(
            RuleViolationCode.neighborNotFound,
            'Vecino no encontrado.',
          ),
        ],
      );
    }
    if ((neighborRow['is_active'] as int? ?? 0) != 1) {
      return AssignmentChangeEvaluation(
        request: request,
        violations: const [
          RuleViolation.hard(
            RuleViolationCode.neighborInactive,
            'El vecino está inactivo. Reactívalo antes de asignarlo.',
          ),
        ],
      );
    }

    final primaryAssignments = await _loadAssignmentSnapshots(db, primary.id);
    final targetAssignments = target == null
        ? <_AssignmentSnapshot>[]
        : await _loadAssignmentSnapshots(db, target.id);

    _AssignmentSnapshot? sourceAssignment;
    _AssignmentSnapshot? targetAssignment;
    if (request.type != AssignmentChangeType.add) {
      sourceAssignment = _findAssignment(
        primaryAssignments,
        request.neighborId,
      );
      if (sourceAssignment == null) {
        return AssignmentChangeEvaluation(
          request: request,
          violations: const [
            RuleViolation.hard(
              RuleViolationCode.assignmentNotFound,
              'La asignación de origen no existe.',
            ),
          ],
        );
      }
      if (!sourceAssignment.isPending) {
        return AssignmentChangeEvaluation(
          request: request,
          violations: const [
            RuleViolation.hard(
              RuleViolationCode.assignmentLocked,
              'La asignación ya tiene asistencia registrada y no se puede mover.',
            ),
          ],
        );
      }
      if (sourceAssignment.isSubstitute &&
          (request.type == AssignmentChangeType.move ||
              request.type == AssignmentChangeType.swap)) {
        return AssignmentChangeEvaluation(
          request: request,
          violations: const [
            RuleViolation.hard(
              RuleViolationCode.substituteNotAllowed,
              'Regulariza primero al refuerzo: no se puede mover ni intercambiar un sustituto.',
            ),
          ],
        );
      }
    }

    switch (request.type) {
      case AssignmentChangeType.add:
        if (_findAssignment(primaryAssignments, request.neighborId) != null) {
          violations.add(
            const RuleViolation.hard(
              RuleViolationCode.duplicateInShift,
              'El vecino ya está asignado a este turno.',
            ),
          );
        }
      case AssignmentChangeType.remove:
        break;
      case AssignmentChangeType.move:
        if (target == null || target.id == primary.id) {
          violations.add(
            const RuleViolation.hard(
              RuleViolationCode.shiftNotFound,
              'Selecciona un turno destino distinto.',
            ),
          );
        } else if (_findAssignment(targetAssignments, request.neighborId) !=
            null) {
          violations.add(
            const RuleViolation.hard(
              RuleViolationCode.slotOccupied,
              'El vecino ya está asignado al turno destino.',
            ),
          );
        } else if (_effectiveCount(targetAssignments) >= target.targetQuota) {
          violations.add(
            const RuleViolation.hard(
              RuleViolationCode.slotOccupied,
              'El turno destino no tiene una vacante libre.',
            ),
          );
        }
      case AssignmentChangeType.swap:
        if (target == null || target.id == primary.id) {
          violations.add(
            const RuleViolation.hard(
              RuleViolationCode.sameShiftSwap,
              'Selecciona dos turnos distintos para intercambiar.',
            ),
          );
        }
        final targetNeighborId = request.targetNeighborId;
        if (targetNeighborId == null ||
            targetNeighborId == request.neighborId) {
          violations.add(
            const RuleViolation.hard(
              RuleViolationCode.targetAssignmentNotFound,
              'Selecciona la asignación que quieres intercambiar.',
            ),
          );
        } else {
          targetAssignment = _findAssignment(
            targetAssignments,
            targetNeighborId,
          );
          if (targetAssignment == null) {
            violations.add(
              const RuleViolation.hard(
                RuleViolationCode.targetAssignmentNotFound,
                'La asignación de destino no existe.',
              ),
            );
          } else if (!targetAssignment.isPending) {
            violations.add(
              const RuleViolation.hard(
                RuleViolationCode.assignmentLocked,
                'La asignación de destino ya tiene asistencia registrada.',
              ),
            );
          } else if (targetAssignment.isSubstitute) {
            violations.add(
              const RuleViolation.hard(
                RuleViolationCode.substituteNotAllowed,
                'No se puede intercambiar con un refuerzo.',
              ),
            );
          }
        }
    }

    if (violations.any((violation) => violation.isHard)) {
      return AssignmentChangeEvaluation(
        request: request,
        violations: violations,
      );
    }

    final settings = await db.query(
      'app_settings',
      where: 'key IN (?, ?)',
      whereArgs: ['min_days_between_shifts', 'allow_under_quota'],
    );
    final settingsMap = {
      for (final row in settings) row['key'] as String: row['value'] as String,
    };
    final minDaysSetting =
        int.tryParse(settingsMap['min_days_between_shifts'] ?? '') ?? 3;
    final minDays = minDaysSetting < 1 ? 1 : minDaysSetting;
    final allowUnderQuota = settingsMap['allow_under_quota'] == '1';

    if (request.type != AssignmentChangeType.remove) {
      final targetDate = request.type == AssignmentChangeType.add
          ? primary.date
          : target!.date;
      final excludedShiftIds = [primary.id, if (target != null) target.id];
      await _checkNeighborAvailability(
        db: db,
        neighborId: request.neighborId,
        targetDate: targetDate,
        excludedShiftIds: excludedShiftIds,
        minDays: minDays,
        label: _neighborName(neighborRow),
        violations: violations,
      );

      final targetTemplate = request.type == AssignmentChangeType.add
          ? primary
          : target!;
      _checkGender(
        neighborRow: neighborRow,
        template: targetTemplate,
        label: _neighborName(neighborRow),
        violations: violations,
      );
    }

    if (request.type == AssignmentChangeType.swap && targetAssignment != null) {
      final targetNeighborRow = await _loadNeighborRow(
        db,
        targetAssignment.neighborId,
      );
      if (targetNeighborRow != null) {
        if ((targetNeighborRow['is_active'] as int? ?? 0) != 1) {
          violations.add(
            RuleViolation.hard(
              RuleViolationCode.neighborInactive,
              '${_neighborName(targetNeighborRow)} está inactivo; reactívalo antes de intercambiarlo.',
            ),
          );
          return AssignmentChangeEvaluation(
            request: request,
            violations: violations,
          );
        }
        await _checkNeighborAvailability(
          db: db,
          neighborId: targetAssignment.neighborId,
          targetDate: primary.date,
          excludedShiftIds: [primary.id, target!.id],
          minDays: minDays,
          label: _neighborName(targetNeighborRow),
          violations: violations,
        );
        _checkGender(
          neighborRow: targetNeighborRow,
          template: primary,
          label: _neighborName(targetNeighborRow),
          violations: violations,
        );
      }
    }

    final primaryResult = _resultingAssignments(
      existing: primaryAssignments,
      removeNeighborId: request.type == AssignmentChangeType.add
          ? null
          : request.neighborId,
      addNeighborId: request.type == AssignmentChangeType.swap
          ? request.targetNeighborId
          : request.type == AssignmentChangeType.add
          ? request.neighborId
          : null,
      template: primary,
      neighborRow: request.type == AssignmentChangeType.swap
          ? await _loadNeighborRow(db, request.targetNeighborId!)
          : neighborRow,
    );
    _checkCoverage(
      shift: primary,
      assignments: primaryResult,
      allowUnderQuota: allowUnderQuota,
      isAdd: request.type == AssignmentChangeType.add,
      violations: violations,
    );

    if (target != null) {
      final targetResult = _resultingAssignments(
        existing: targetAssignments,
        removeNeighborId: request.type == AssignmentChangeType.swap
            ? request.targetNeighborId
            : null,
        addNeighborId: request.type == AssignmentChangeType.add
            ? null
            : request.neighborId,
        template: target,
        neighborRow: neighborRow,
      );
      _checkCoverage(
        shift: target,
        assignments: targetResult,
        allowUnderQuota: allowUnderQuota,
        isAdd: false,
        violations: violations,
      );
    }

    return AssignmentChangeEvaluation(request: request, violations: violations);
  }

  Future<void> _applyAssignmentChange(
    DatabaseExecutor db,
    AssignmentChangeRequest request,
    AssignmentChangeEvaluation evaluation,
  ) async {
    final affectedShiftIds = <String>{request.shiftId};
    if (request.targetShiftId != null) {
      affectedShiftIds.add(request.targetShiftId!);
    }

    switch (request.type) {
      case AssignmentChangeType.add:
        final shift = await _loadShiftContext(db, request.shiftId);
        final neighborRow = await _loadNeighborRow(db, request.neighborId);
        await db.insert(
          'shift_assignments',
          _newAssignmentMap(
            shiftId: request.shiftId,
            neighborId: request.neighborId,
            effectiveProfile: _effectiveProfile(
              neighborRow!,
              shift!.templateMap,
            ),
          ),
        );
      case AssignmentChangeType.remove:
        await db.delete(
          'shift_assignments',
          where: 'scheduled_shift_id = ? AND neighbor_id = ?',
          whereArgs: [request.shiftId, request.neighborId],
        );
      case AssignmentChangeType.move:
        final target = await _loadShiftContext(db, request.targetShiftId!);
        final neighborRow = await _loadNeighborRow(db, request.neighborId);
        await db.update(
          'shift_assignments',
          {
            'scheduled_shift_id': request.targetShiftId,
            'effective_operational_profile': _effectiveProfile(
              neighborRow!,
              target!.templateMap,
            ).value,
          },
          where: 'scheduled_shift_id = ? AND neighbor_id = ?',
          whereArgs: [request.shiftId, request.neighborId],
        );
      case AssignmentChangeType.swap:
        final target = await _loadShiftContext(db, request.targetShiftId!);
        final primary = await _loadShiftContext(db, request.shiftId);
        final sourceNeighbor = await _loadNeighborRow(db, request.neighborId);
        final targetNeighbor = await _loadNeighborRow(
          db,
          request.targetNeighborId!,
        );

        await db.delete(
          'shift_assignments',
          where: 'scheduled_shift_id = ? AND neighbor_id = ?',
          whereArgs: [request.shiftId, request.neighborId],
        );
        await db.delete(
          'shift_assignments',
          where: 'scheduled_shift_id = ? AND neighbor_id = ?',
          whereArgs: [request.targetShiftId, request.targetNeighborId],
        );
        await db.insert(
          'shift_assignments',
          _newAssignmentMap(
            shiftId: request.shiftId,
            neighborId: request.targetNeighborId!,
            effectiveProfile: _effectiveProfile(
              targetNeighbor!,
              primary!.templateMap,
            ),
          ),
        );
        await db.insert(
          'shift_assignments',
          _newAssignmentMap(
            shiftId: request.targetShiftId!,
            neighborId: request.neighborId,
            effectiveProfile: _effectiveProfile(
              sourceNeighbor!,
              target!.templateMap,
            ),
          ),
        );
    }

    for (final shiftId in affectedShiftIds) {
      final status = await calculateCoverageStatus(db, shiftId);
      await db.update(
        'scheduled_shifts',
        {'status': status},
        where: 'id = ?',
        whereArgs: [shiftId],
      );
    }

    await writeChangeLog(
      db,
      action: ChangeLogAction.values.firstWhere(
        (action) => action.value == request.type.name.toUpperCase(),
      ),
      shiftId: request.shiftId,
      neighborId: request.neighborId,
      targetShiftId: request.targetShiftId,
      targetNeighborId: request.targetNeighborId,
      reason: request.reason,
      violations: jsonEncode(
        evaluation.violations.map((violation) => violation.toJson()).toList(),
      ),
    );
  }

  Map<String, Object?> _newAssignmentMap({
    required String shiftId,
    required String neighborId,
    required OperationalProfile effectiveProfile,
  }) {
    return {
      'id': const Uuid().v4(),
      'scheduled_shift_id': shiftId,
      'neighbor_id': neighborId,
      'is_substitute': 0,
      'substitute_for_neighbor_id': null,
      'attendance_status': AttendanceStatus.pendiente.value,
      'effective_operational_profile': effectiveProfile.value,
      'balance_impacted': 0,
    };
  }

  Future<_ShiftContext?> _loadShiftContext(
    DatabaseExecutor db,
    String shiftId,
  ) async {
    final rows = await db.rawQuery(
      '''
      SELECT s.id, s.date, s.status, s.shift_template_id,
             COALESCE(s.template_name, t.name) AS template_name,
             COALESCE(s.allowed_gender, t.allowed_gender) AS allowed_gender,
             COALESCE(s.target_quota, t.target_quota) AS target_quota,
             COALESCE(s.min_active_profiles, t.min_active_profiles)
               AS min_active_profiles,
             COALESCE(s.start_time, t.start_time) AS start_time,
             COALESCE(s.end_time, t.end_time) AS end_time
      FROM scheduled_shifts s
      JOIN shift_templates t ON s.shift_template_id = t.id
      WHERE s.id = ?
    ''',
      [shiftId],
    );
    if (rows.isEmpty) return null;
    return _ShiftContext.fromRow(rows.first);
  }

  Future<Map<String, Object?>?> _loadNeighborRow(
    DatabaseExecutor db,
    String neighborId,
  ) async {
    final rows = await db.query(
      'neighbors',
      where: 'id = ?',
      whereArgs: [neighborId],
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<_AssignmentSnapshot>> _loadAssignmentSnapshots(
    DatabaseExecutor db,
    String shiftId,
  ) async {
    final rows = await db.query(
      'shift_assignments',
      where: 'scheduled_shift_id = ?',
      whereArgs: [shiftId],
    );
    return rows.map(_AssignmentSnapshot.fromRow).toList();
  }

  _AssignmentSnapshot? _findAssignment(
    List<_AssignmentSnapshot> assignments,
    String neighborId,
  ) {
    for (final assignment in assignments) {
      if (assignment.neighborId == neighborId) return assignment;
    }
    return null;
  }

  int _effectiveCount(List<_AssignmentSnapshot> assignments) =>
      assignments.where((assignment) => !assignment.isAbsent).length;

  List<_AssignmentSnapshot> _resultingAssignments({
    required List<_AssignmentSnapshot> existing,
    required String? removeNeighborId,
    required String? addNeighborId,
    required _ShiftContext template,
    required Map<String, Object?>? neighborRow,
  }) {
    final result = existing
        .where((assignment) => assignment.neighborId != removeNeighborId)
        .toList();
    if (addNeighborId != null && neighborRow != null) {
      result.add(
        _AssignmentSnapshot.virtual(
          neighborId: addNeighborId,
          effectiveProfile: _effectiveProfile(
            neighborRow,
            template.templateMap,
          ),
        ),
      );
    }
    return result;
  }

  Future<void> _checkNeighborAvailability({
    required DatabaseExecutor db,
    required String neighborId,
    required DateTime targetDate,
    required List<String> excludedShiftIds,
    required int minDays,
    required String label,
    required List<RuleViolation> violations,
  }) async {
    final placeholders = List.filled(excludedShiftIds.length, '?').join(', ');
    final rows = await db.rawQuery(
      '''
      SELECT s.date
      FROM scheduled_shifts s
      JOIN shift_assignments a ON s.id = a.scheduled_shift_id
      WHERE a.neighbor_id = ?
        AND a.attendance_status != 'FALTA'
        AND s.id NOT IN ($placeholders)
    ''',
      [neighborId, ...excludedShiftIds],
    );

    var hasSameDayConflict = false;
    int? closestRestDifference;
    for (final row in rows) {
      final date = DateTime.parse(row['date'] as String);
      final difference = _dayDifference(date, targetDate).abs();
      if (difference == 0) {
        hasSameDayConflict = true;
      } else if (difference <= minDays) {
        closestRestDifference ??= difference;
      }
    }

    if (hasSameDayConflict) {
      violations.add(
        RuleViolation.hard(
          RuleViolationCode.sameDayConflict,
          '$label ya tiene otro turno el mismo día.',
        ),
      );
    } else if (closestRestDifference != null) {
      violations.add(
        RuleViolation.soft(
          RuleViolationCode.restPeriod,
          '$label no cumple el descanso mínimo de $minDays días '
          '(quedaría a $closestRestDifference).',
        ),
      );
    }
  }

  void _checkGender({
    required Map<String, Object?> neighborRow,
    required _ShiftContext template,
    required String label,
    required List<RuleViolation> violations,
  }) {
    final isWoman = neighborRow['gender'] == Gender.female.value;
    if (template.allowedGender == AllowedGenderPolicy.femaleOnly && !isWoman) {
      violations.add(
        RuleViolation.hard(
          RuleViolationCode.genderPolicy,
          '$label no puede entrar en un turno de solo mujeres.',
        ),
      );
    }
  }

  void _checkCoverage({
    required _ShiftContext shift,
    required List<_AssignmentSnapshot> assignments,
    required bool allowUnderQuota,
    required bool isAdd,
    required List<RuleViolation> violations,
  }) {
    final effective = assignments
        .where((assignment) => !assignment.isAbsent)
        .toList();
    final activeCount = effective
        .where(
          (assignment) =>
              assignment.effectiveProfile == OperationalProfile.active,
        )
        .length;

    if (effective.length > shift.targetQuota) {
      violations.add(
        RuleViolation.soft(
          RuleViolationCode.targetQuota,
          '${shift.templateName} queda por encima del cupo '
          '(${effective.length}/${shift.targetQuota}).',
        ),
      );
      return;
    }

    // Adding a person never worsens coverage: it must not require an override
    // just because the shift remains under quota or active minimum.
    if (isAdd) return;

    if (effective.length < shift.targetQuota ||
        activeCount < shift.minActiveProfiles) {
      if (!allowUnderQuota) {
        violations.add(
          RuleViolation.hard(
            RuleViolationCode.underQuotaNotAllowed,
            'La configuración no permite dejar ${shift.templateName} con déficit.',
          ),
        );
      }
    }
  }

  String _neighborName(Map<String, Object?> row) =>
      row['full_name'] as String? ?? 'El vecino';

  int _dayDifference(DateTime a, DateTime b) {
    final utcA = DateTime.utc(a.year, a.month, a.day);
    final utcB = DateTime.utc(b.year, b.month, b.day);
    return utcB.difference(utcA).inDays;
  }

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  String _dateString(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  bool _hasEndedAt(
    String date,
    String? startTime,
    String? endTime,
    DateTime clock,
  ) {
    final day = DateTime.parse(date);
    final startParts = (startTime ?? '00:00').split(':');
    final endParts = (endTime ?? '00:00').split(':');
    final start = DateTime(
      day.year,
      day.month,
      day.day,
      int.tryParse(startParts.first) ?? 0,
      startParts.length > 1 ? int.tryParse(startParts[1]) ?? 0 : 0,
    );
    var end = DateTime(
      day.year,
      day.month,
      day.day,
      int.tryParse(endParts.first) ?? 0,
      endParts.length > 1 ? int.tryParse(endParts[1]) ?? 0 : 0,
    );
    if (!end.isAfter(start)) {
      end = DateTime(
        day.year,
        day.month,
        day.day + 1,
        int.tryParse(endParts.first) ?? 0,
        endParts.length > 1 ? int.tryParse(endParts[1]) ?? 0 : 0,
      );
    }
    return !clock.isBefore(end);
  }
}

class _ShiftContext {
  final String id;
  final DateTime date;
  final ShiftStatus status;
  final String shiftTemplateId;
  final String templateName;
  final AllowedGenderPolicy allowedGender;
  final int targetQuota;
  final int minActiveProfiles;
  final String startTime;
  final String endTime;

  const _ShiftContext({
    required this.id,
    required this.date,
    required this.status,
    required this.shiftTemplateId,
    required this.templateName,
    required this.allowedGender,
    required this.targetQuota,
    required this.minActiveProfiles,
    required this.startTime,
    required this.endTime,
  });

  bool get isAudited => status == ShiftStatus.auditado;

  Map<String, Object?> get templateMap => {
    'allowed_gender': allowedGender.value,
  };

  DateTime get startsAt {
    final parts = startTime.split(':');
    return DateTime(
      date.year,
      date.month,
      date.day,
      int.tryParse(parts.first) ?? 0,
      parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
    );
  }

  DateTime get endsAt {
    final parts = endTime.split(':');
    final start = startsAt;
    final end = DateTime(
      date.year,
      date.month,
      date.day,
      int.tryParse(parts.first) ?? 0,
      parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
    );
    if (!end.isAfter(start)) {
      return DateTime(
        date.year,
        date.month,
        date.day + 1,
        int.tryParse(parts.first) ?? 0,
        parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
      );
    }
    return end;
  }

  bool hasEnded(DateTime clock) => !clock.isBefore(endsAt);

  /// Planning operations are only legal before the shift starts. Once it is in
  /// progress, only the audit/reopen flow may touch it.
  bool canBePlannedAt(DateTime clock) => startsAt.isAfter(clock);

  factory _ShiftContext.fromRow(Map<String, Object?> row) {
    return _ShiftContext(
      id: row['id'] as String,
      date: DateTime.parse(row['date'] as String),
      status: ShiftStatus.fromString(row['status'] as String),
      shiftTemplateId: row['shift_template_id'] as String,
      templateName: row['template_name'] as String,
      allowedGender: AllowedGenderPolicy.fromString(
        row['allowed_gender'] as String,
      ),
      targetQuota: row['target_quota'] as int,
      minActiveProfiles: row['min_active_profiles'] as int,
      startTime: row['start_time'] as String,
      endTime: row['end_time'] as String,
    );
  }
}

class _AssignmentSnapshot {
  final String neighborId;
  final AttendanceStatus attendanceStatus;
  final OperationalProfile effectiveProfile;
  final bool isSubstitute;

  const _AssignmentSnapshot({
    required this.neighborId,
    required this.attendanceStatus,
    required this.effectiveProfile,
    required this.isSubstitute,
  });

  bool get isPending => attendanceStatus == AttendanceStatus.pendiente;
  bool get isAbsent => attendanceStatus == AttendanceStatus.falta;

  factory _AssignmentSnapshot.fromRow(Map<String, Object?> row) {
    return _AssignmentSnapshot(
      neighborId: row['neighbor_id'] as String,
      attendanceStatus: AttendanceStatus.fromString(
        row['attendance_status'] as String,
      ),
      effectiveProfile: OperationalProfile.fromString(
        row['effective_operational_profile'] as String,
      ),
      isSubstitute: (row['is_substitute'] as int? ?? 0) == 1,
    );
  }

  factory _AssignmentSnapshot.virtual({
    required String neighborId,
    required OperationalProfile effectiveProfile,
  }) {
    return _AssignmentSnapshot(
      neighborId: neighborId,
      attendanceStatus: AttendanceStatus.pendiente,
      effectiveProfile: effectiveProfile,
      isSubstitute: false,
    );
  }
}
