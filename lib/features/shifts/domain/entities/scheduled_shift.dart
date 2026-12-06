import 'package:equatable/equatable.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';

enum ShiftStatus {
  planificado('PLANIFICADO'),
  replanificado('REPLANIFICADO'),
  enCurso('EN_CURSO'),
  auditado('AUDITADO'),
  deficitOperativo('DEFICIT_OPERATIVO');

  final String value;
  const ShiftStatus(this.value);

  static ShiftStatus fromString(String val) =>
      ShiftStatus.values.firstWhere((e) => e.value == val);

  String get displayName {
    switch (this) {
      case ShiftStatus.planificado:
        return 'Planificado';
      case ShiftStatus.replanificado:
        return 'Replanificado';
      case ShiftStatus.enCurso:
        return 'En curso';
      case ShiftStatus.auditado:
        return 'Auditado';
      case ShiftStatus.deficitOperativo:
        return 'Déficit operativo';
    }
  }
}

enum AttendanceStatus {
  pendiente('PENDIENTE'),
  presente('PRESENTE'),
  falta('FALTA');

  final String value;
  const AttendanceStatus(this.value);

  static AttendanceStatus fromString(String val) =>
      AttendanceStatus.values.firstWhere((e) => e.value == val);

  String get displayName {
    switch (this) {
      case AttendanceStatus.pendiente:
        return 'Pendiente';
      case AttendanceStatus.presente:
        return 'Presente';
      case AttendanceStatus.falta:
        return 'Falta';
    }
  }
}

class ShiftAssignmentEntity extends Equatable {
  final String id;
  final String scheduledShiftId;
  final String neighborId;
  final NeighborEntity? neighbor;
  final bool isSubstitute;
  final String? substituteForNeighborId;
  final AttendanceStatus attendanceStatus;
  final OperationalProfile effectiveOperationalProfile;
  final bool balanceImpacted;

  const ShiftAssignmentEntity({
    required this.id,
    required this.scheduledShiftId,
    required this.neighborId,
    this.neighbor,
    required this.isSubstitute,
    this.substituteForNeighborId,
    required this.attendanceStatus,
    required this.effectiveOperationalProfile,
    required this.balanceImpacted,
  });

  factory ShiftAssignmentEntity.fromMap(
    Map<String, dynamic> map, {
    NeighborEntity? neighbor,
  }) {
    return ShiftAssignmentEntity(
      id: map['id'] as String,
      scheduledShiftId: map['scheduled_shift_id'] as String,
      neighborId: map['neighbor_id'] as String,
      neighbor: neighbor,
      isSubstitute: (map['is_substitute'] as int) == 1,
      substituteForNeighborId: map['substitute_for_neighbor_id'] as String?,
      attendanceStatus: AttendanceStatus.fromString(
        map['attendance_status'] as String,
      ),
      effectiveOperationalProfile: OperationalProfile.fromString(
        map['effective_operational_profile'] as String,
      ),
      balanceImpacted: (map['balance_impacted'] as int) == 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'scheduled_shift_id': scheduledShiftId,
      'neighbor_id': neighborId,
      'is_substitute': isSubstitute ? 1 : 0,
      'substitute_for_neighbor_id': substituteForNeighborId,
      'attendance_status': attendanceStatus.value,
      'effective_operational_profile': effectiveOperationalProfile.value,
      'balance_impacted': balanceImpacted ? 1 : 0,
    };
  }

  @override
  List<Object?> get props => [
    id,
    scheduledShiftId,
    neighborId,
    neighbor,
    isSubstitute,
    substituteForNeighborId,
    attendanceStatus,
    effectiveOperationalProfile,
    balanceImpacted,
  ];
}

class ScheduledShiftEntity extends Equatable {
  final String id;
  final DateTime date;
  final String shiftTemplateId;
  final ShiftTemplateEntity? template;
  final ShiftStatus status;
  final String? notes;
  final List<ShiftAssignmentEntity> assignments;

  const ScheduledShiftEntity({
    required this.id,
    required this.date,
    required this.shiftTemplateId,
    this.template,
    required this.status,
    this.notes,
    this.assignments = const [],
  });

  /// Assignments that still represent a person covering the shift. An absence
  /// stays in the table for the ledger, but no longer occupies a slot.
  List<ShiftAssignmentEntity> get effectiveAssignments => assignments
      .where((a) => a.attendanceStatus != AttendanceStatus.falta)
      .toList();

  int get currentCount => effectiveAssignments.length;

  int get activeProfilesCount => effectiveAssignments
      .where((a) => a.effectiveOperationalProfile == OperationalProfile.active)
      .length;

  bool get meetsSecurityRequirements =>
      template == null || activeProfilesCount >= template!.minActiveProfiles;

  bool get isUnderQuota =>
      template != null && currentCount < template!.targetQuota;

  bool get isCoverageDeficit => isUnderQuota || !meetsSecurityRequirements;

  DateTime get startsAt {
    final parts = (template?.startTime ?? '00:00').split(':');
    return DateTime(
      date.year,
      date.month,
      date.day,
      int.tryParse(parts.first) ?? 0,
      parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
    );
  }

  DateTime get endsAt {
    final parts = (template?.endTime ?? '00:00').split(':');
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

  bool hasEnded(DateTime now) => !now.isBefore(endsAt);

  /// `EN_CURSO` is derived from the clock instead of being persisted. This
  /// keeps it correct without a background job that mutates rows.
  bool isOngoing(DateTime now) =>
      !now.isBefore(startsAt) && now.isBefore(endsAt);

  String displayStatus(DateTime now) =>
      isOngoing(now) ? 'En curso' : status.displayName;

  factory ScheduledShiftEntity.fromMap(
    Map<String, dynamic> map, {
    ShiftTemplateEntity? template,
    List<ShiftAssignmentEntity> assignments = const [],
  }) {
    return ScheduledShiftEntity(
      id: map['id'] as String,
      date: DateTime.parse(map['date'] as String),
      shiftTemplateId: map['shift_template_id'] as String,
      template: template,
      status: ShiftStatus.fromString(map['status'] as String),
      notes: map['notes'] as String?,
      assignments: assignments,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date.toIso8601String().split('T')[0],
      'shift_template_id': shiftTemplateId,
      'template_name': template?.name,
      'start_time': template?.startTime,
      'end_time': template?.endTime,
      'target_quota': template?.targetQuota,
      'min_active_profiles': template?.minActiveProfiles,
      'allowed_gender': template?.allowedGender.value,
      'display_order': template?.displayOrder,
      'status': status.value,
      'notes': notes,
    };
  }

  @override
  List<Object?> get props => [
    id,
    date,
    shiftTemplateId,
    template,
    status,
    notes,
    assignments,
  ];
}
