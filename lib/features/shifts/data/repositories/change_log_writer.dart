import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'package:rondon/features/shifts/domain/entities/schedule_change_log_entry.dart';

/// Writes an append-only change-log row with a snapshot of the shift(s) it
/// references. The snapshot is what keeps the history readable after a shift is
/// deleted and the foreign key is set to null.
Future<void> writeChangeLog(
  DatabaseExecutor db, {
  required ChangeLogAction action,
  required String shiftId,
  String? neighborId,
  String? targetShiftId,
  String? targetNeighborId,
  String? reason,
  String? violations,
}) async {
  final source = await _shiftSnapshot(db, shiftId);
  final target = targetShiftId == null
      ? null
      : await _shiftSnapshot(db, targetShiftId);
  final cleanReason = reason?.trim();

  await db.insert('schedule_change_log', {
    'id': const Uuid().v4(),
    'action': action.value,
    'shift_id': shiftId,
    'neighbor_id': neighborId,
    'target_shift_id': targetShiftId,
    'target_neighbor_id': targetNeighborId,
    'reason': cleanReason == null || cleanReason.isEmpty ? null : cleanReason,
    'violations': violations,
    'shift_date': source?.date,
    'shift_template_id': source?.templateId,
    'shift_template_name': source?.templateName,
    'target_shift_date': target?.date,
    'target_shift_template_id': target?.templateId,
    'target_shift_template_name': target?.templateName,
    'shift_snapshot_id': shiftId,
    'target_shift_snapshot_id': targetShiftId,
  });
}

Future<({String date, String? templateId, String? templateName})?>
_shiftSnapshot(DatabaseExecutor db, String shiftId) async {
  final rows = await db.rawQuery(
    '''
    SELECT s.date,
           s.shift_template_id,
           COALESCE(s.template_name, t.name) AS template_name
    FROM scheduled_shifts s
    LEFT JOIN shift_templates t ON t.id = s.shift_template_id
    WHERE s.id = ?
  ''',
    [shiftId],
  );
  if (rows.isEmpty) return null;
  final row = rows.first;
  return (
    date: row['date'] as String,
    templateId: row['shift_template_id'] as String?,
    templateName: row['template_name'] as String?,
  );
}
