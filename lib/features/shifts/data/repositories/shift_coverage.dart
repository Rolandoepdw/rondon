import 'package:sqflite/sqflite.dart';

import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';

/// Recomputes the planning status of a shift from its frozen template snapshot
/// and its assignments. Shared by every write path so a deactivation or a
/// substitution cannot leave a stale status behind.
Future<String> calculateCoverageStatus(
  DatabaseExecutor db,
  String shiftId,
) async {
  final shiftRows = await db.rawQuery(
    '''
    SELECT COALESCE(s.target_quota, t.target_quota) AS target_quota,
           COALESCE(s.min_active_profiles, t.min_active_profiles)
             AS min_active_profiles
    FROM scheduled_shifts s
    JOIN shift_templates t ON s.shift_template_id = t.id
    WHERE s.id = ?
  ''',
    [shiftId],
  );
  if (shiftRows.isEmpty) return ShiftStatus.deficitOperativo.value;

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
  final quota = shiftRows.first['target_quota'] as int;
  final minActive = shiftRows.first['min_active_profiles'] as int;

  final isCovered = effective.length >= quota && activeCount >= minActive;
  return isCovered
      ? ShiftStatus.replanificado.value
      : ShiftStatus.deficitOperativo.value;
}
