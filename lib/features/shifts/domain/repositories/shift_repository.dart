import 'package:dartz/dartz.dart';
import 'package:rondon/core/error/failures.dart';
import 'package:rondon/features/shifts/domain/entities/assignment_change.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_change_log_entry.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';

class PendingAuditPage {
  final List<ScheduledShiftEntity> shifts;
  final int total;

  const PendingAuditPage({required this.shifts, required this.total});
}

class ChangeLogPageResult {
  final List<ScheduleChangeLogEntry> entries;
  final int total;

  const ChangeLogPageResult({required this.entries, required this.total});
}

abstract class IShiftRepository {
  Future<Either<Failure, List<ScheduledShiftEntity>>> getShiftsByDateRange(
    DateTime start,
    DateTime end,
  );
  Future<Either<Failure, ScheduledShiftEntity?>> getShiftById(String id);

  /// Ended, not-yet-audited shifts. Only loads the requested page instead of
  /// the whole history; [total] lets the dashboard show the real count.
  Future<Either<Failure, PendingAuditPage>> getPendingAudits({
    int limit = 20,
    int offset = 0,
  });
  Future<Either<Failure, void>> saveGeneratedShifts(
    List<ScheduledShiftEntity> shifts,
  );

  Future<Either<Failure, void>> executeSubstitution({
    required String shiftId,
    required String originalNeighborId,
    required String? substituteNeighborId,
    required OperationalProfile effectiveProfile,
  });

  Future<Either<Failure, void>> auditShiftAttendance({
    required String shiftId,
    required Map<String, AttendanceStatus> attendanceMap,
    String? notes,
  });

  /// Last date on which the neighbor is committed to a shift, on or before
  /// [onOrBefore]. Pending (not yet audited) shifts count: an assignment already
  /// exists and the person must rest either way. Only a recorded absence frees
  /// the date.
  Future<Either<Failure, DateTime?>> getLastAssignedShiftDate(
    String neighborId,
    DateTime onOrBefore,
  );

  /// True when the neighbor has any shift within [minDays] days of
  /// [targetDate], in the past or in the future. Used to guard substitutions.
  Future<Either<Failure, bool>> hasShiftWithinRestWindow(
    String neighborId,
    DateTime targetDate,
    int minDays,
  );

  /// Read-only evaluation of a manual planning change. Used by the UI to show
  /// hard/soft warnings before applying.
  Future<Either<Failure, AssignmentChangeEvaluation>> evaluateAssignmentChange(
    AssignmentChangeRequest request,
  );

  /// Applies a manual planning change atomically. Returns [applied] false when
  /// hard violations exist or soft violations require an override/reason.
  Future<Either<Failure, AssignmentChangeResult>> changeAssignment(
    AssignmentChangeRequest request,
  );

  /// Reopens an audited shift: compensating ledger entries revert the point
  /// movements, assignment flags return to pending and the shift can be
  /// audited again. The reason is written to the change log.
  Future<Either<Failure, void>> reopenShiftAudit({
    required String shiftId,
    required String reason,
  });

  /// Removes a planned shift. Audited shifts and shifts with ledger history are
  /// protected so accounting history is never silently destroyed.
  Future<Either<Failure, void>> deleteShift(String shiftId, {String? reason});

  /// Append-only planning history, newest first, with optional filters.
  Future<Either<Failure, List<ScheduleChangeLogEntry>>> getChangeLog({
    String? shiftId,
    String? neighborId,
    DateTime? from,
    DateTime? to,
    String? action,
    String? search,
  });

  /// Paginated change log with the total number of matching rows.
  Future<Either<Failure, ChangeLogPageResult>> getChangeLogPage({
    String? shiftId,
    String? neighborId,
    DateTime? from,
    DateTime? to,
    String? action,
    String? search,
    int limit = 100,
    int offset = 0,
  });
}
