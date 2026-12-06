import 'dart:convert';

import 'package:equatable/equatable.dart';

enum ChangeLogAction {
  add('ADD', 'Asignación'),
  remove('REMOVE', 'Retirada'),
  move('MOVE', 'Movimiento'),
  swap('SWAP', 'Intercambio'),
  replace('REPLACE', 'Sustitución'),
  reopenAudit('REOPEN_AUDIT', 'Reapertura de auditoría'),
  deleteShift('DELETE_SHIFT', 'Turno eliminado');

  final String value;
  final String displayName;
  const ChangeLogAction(this.value, this.displayName);

  static ChangeLogAction fromString(String value) {
    return ChangeLogAction.values.firstWhere(
      (action) => action.value == value,
      orElse: () => ChangeLogAction.add,
    );
  }
}

/// One row of the manual planning change log, enriched with the display data
/// the history screen needs. The log itself stays append-only.
class ScheduleChangeLogEntry extends Equatable {
  final String id;
  final ChangeLogAction action;
  final String? shiftId;
  final DateTime? shiftDate;
  final String? shiftTemplateName;
  final String? neighborId;
  final String? neighborName;
  final String? targetShiftId;
  final DateTime? targetShiftDate;
  final String? targetShiftTemplateName;
  final String? targetNeighborId;
  final String? targetNeighborName;
  final String? reason;
  final List<String> violationMessages;
  final DateTime createdAt;

  const ScheduleChangeLogEntry({
    required this.id,
    required this.action,
    required this.shiftId,
    this.shiftDate,
    this.shiftTemplateName,
    this.neighborId,
    this.neighborName,
    this.targetShiftId,
    this.targetShiftDate,
    this.targetShiftTemplateName,
    this.targetNeighborId,
    this.targetNeighborName,
    this.reason,
    this.violationMessages = const [],
    required this.createdAt,
  });

  factory ScheduleChangeLogEntry.fromMap(Map<String, Object?> map) {
    return ScheduleChangeLogEntry(
      id: map['id'] as String,
      action: ChangeLogAction.fromString(map['action'] as String),
      shiftId: map['shift_id'] as String?,
      shiftDate: _parseDate(map['shift_date']),
      shiftTemplateName: map['shift_template_name'] as String?,
      neighborId: map['neighbor_id'] as String?,
      neighborName: map['neighbor_name'] as String?,
      targetShiftId: map['target_shift_id'] as String?,
      targetShiftDate: _parseDate(map['target_shift_date']),
      targetShiftTemplateName: map['target_shift_template_name'] as String?,
      targetNeighborId: map['target_neighbor_id'] as String?,
      targetNeighborName: map['target_neighbor_name'] as String?,
      reason: map['reason'] as String?,
      violationMessages: _decodeViolations(map['violations'] as String?),
      createdAt: _parseTimestamp(map['created_at'] as String),
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  static DateTime _parseTimestamp(String raw) {
    final normalized = raw.contains('T') ? raw : raw.replaceFirst(' ', 'T');
    final withZone = normalized.endsWith('Z') ? normalized : '${normalized}Z';
    return DateTime.parse(withZone).toLocal();
  }

  static List<String> _decodeViolations(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => item['message'])
          .whereType<String>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  List<Object?> get props => [
    id,
    action,
    shiftId,
    shiftDate,
    shiftTemplateName,
    neighborId,
    neighborName,
    targetShiftId,
    targetShiftDate,
    targetShiftTemplateName,
    targetNeighborId,
    targetNeighborName,
    reason,
    violationMessages,
    createdAt,
  ];
}
