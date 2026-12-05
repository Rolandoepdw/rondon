import 'package:equatable/equatable.dart';

/// A calendar exception: a night (or one template on that night) that must not
/// be planned. A null [shiftTemplateId] means every template for that date.
class ScheduleExceptionEntity extends Equatable {
  final String id;
  final DateTime date;
  final String? shiftTemplateId;
  final String? shiftTemplateName;
  final String? reason;
  final DateTime createdAt;

  const ScheduleExceptionEntity({
    required this.id,
    required this.date,
    this.shiftTemplateId,
    this.shiftTemplateName,
    this.reason,
    required this.createdAt,
  });

  bool get appliesToAllTemplates => shiftTemplateId == null;

  factory ScheduleExceptionEntity.fromMap(Map<String, Object?> map) {
    return ScheduleExceptionEntity(
      id: map['id'] as String,
      date: DateTime.parse(map['date'] as String),
      shiftTemplateId: map['shift_template_id'] as String?,
      shiftTemplateName: map['shift_template_name'] as String?,
      reason: map['reason'] as String?,
      createdAt: _parseTimestamp(map['created_at'] as String),
    );
  }

  static DateTime _parseTimestamp(String raw) {
    final normalized = raw.contains('T') ? raw : raw.replaceFirst(' ', 'T');
    final withZone = normalized.endsWith('Z') ? normalized : '${normalized}Z';
    return DateTime.parse(withZone).toLocal();
  }

  @override
  List<Object?> get props => [
    id,
    date,
    shiftTemplateId,
    shiftTemplateName,
    reason,
    createdAt,
  ];
}
