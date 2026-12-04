import 'package:equatable/equatable.dart';

enum AssignmentChangeType { add, remove, move, swap }

enum RuleViolationCode {
  shiftNotFound,
  shiftAudited,
  pastShiftLocked,
  neighborNotFound,
  neighborInactive,
  assignmentNotFound,
  targetAssignmentNotFound,
  slotOccupied,
  duplicateInShift,
  sameDayConflict,
  sameShiftSwap,
  substituteNotAllowed,
  assignmentLocked,
  restPeriod,
  genderPolicy,
  minActiveProfiles,
  targetQuota,
  underQuotaNotAllowed,
  reasonRequired,
}

class RuleViolation extends Equatable {
  final RuleViolationCode code;
  final String message;
  final bool isHard;

  const RuleViolation({
    required this.code,
    required this.message,
    required this.isHard,
  });

  const RuleViolation.hard(this.code, this.message) : isHard = true;
  const RuleViolation.soft(this.code, this.message) : isHard = false;

  @override
  List<Object?> get props => [code, message, isHard];

  Map<String, dynamic> toJson() => {
    'code': code.name,
    'message': message,
    'hard': isHard,
  };
}

class AssignmentChangeRequest extends Equatable {
  final AssignmentChangeType type;

  /// Source shift for remove/move/swap. Target shift for add.
  final String shiftId;

  /// Neighbor leaving the shift (remove/move/swap) or entering it (add).
  final String neighborId;

  /// Destination shift for move/swap.
  final String? targetShiftId;

  /// Neighbor leaving the destination shift in a swap.
  final String? targetNeighborId;

  final String? reason;
  final bool allowOverride;

  const AssignmentChangeRequest({
    required this.type,
    required this.shiftId,
    required this.neighborId,
    this.targetShiftId,
    this.targetNeighborId,
    this.reason,
    this.allowOverride = false,
  });

  const AssignmentChangeRequest.add({
    required String shiftId,
    required String neighborId,
    String? reason,
    bool allowOverride = false,
  }) : this(
         type: AssignmentChangeType.add,
         shiftId: shiftId,
         neighborId: neighborId,
         reason: reason,
         allowOverride: allowOverride,
       );

  const AssignmentChangeRequest.remove({
    required String shiftId,
    required String neighborId,
    String? reason,
    bool allowOverride = false,
  }) : this(
         type: AssignmentChangeType.remove,
         shiftId: shiftId,
         neighborId: neighborId,
         reason: reason,
         allowOverride: allowOverride,
       );

  const AssignmentChangeRequest.move({
    required String shiftId,
    required String neighborId,
    required String targetShiftId,
    String? reason,
    bool allowOverride = false,
  }) : this(
         type: AssignmentChangeType.move,
         shiftId: shiftId,
         neighborId: neighborId,
         targetShiftId: targetShiftId,
         reason: reason,
         allowOverride: allowOverride,
       );

  const AssignmentChangeRequest.swap({
    required String shiftId,
    required String neighborId,
    required String targetShiftId,
    required String targetNeighborId,
    String? reason,
    bool allowOverride = false,
  }) : this(
         type: AssignmentChangeType.swap,
         shiftId: shiftId,
         neighborId: neighborId,
         targetShiftId: targetShiftId,
         targetNeighborId: targetNeighborId,
         reason: reason,
         allowOverride: allowOverride,
       );

  AssignmentChangeRequest copyWith({String? reason, bool? allowOverride}) {
    return AssignmentChangeRequest(
      type: type,
      shiftId: shiftId,
      neighborId: neighborId,
      targetShiftId: targetShiftId,
      targetNeighborId: targetNeighborId,
      reason: reason ?? this.reason,
      allowOverride: allowOverride ?? this.allowOverride,
    );
  }

  @override
  List<Object?> get props => [
    type,
    shiftId,
    neighborId,
    targetShiftId,
    targetNeighborId,
    reason,
    allowOverride,
  ];
}

class AssignmentChangeEvaluation extends Equatable {
  final AssignmentChangeRequest request;
  final List<RuleViolation> violations;

  const AssignmentChangeEvaluation({
    required this.request,
    required this.violations,
  });

  AssignmentChangeEvaluation.blocked(this.request, RuleViolation violation)
    : violations = [violation];

  bool get hasHardViolation => violations.any((violation) => violation.isHard);
  bool get hasSoftViolation => violations.any((violation) => !violation.isHard);
  bool get canApplyWithoutOverride => violations.isEmpty;
  bool get requiresOverride => !hasHardViolation && hasSoftViolation;

  List<RuleViolation> get hardViolations =>
      violations.where((violation) => violation.isHard).toList();
  List<RuleViolation> get softViolations =>
      violations.where((violation) => !violation.isHard).toList();

  @override
  List<Object?> get props => [request, violations];
}

class AssignmentChangeResult extends Equatable {
  final AssignmentChangeEvaluation evaluation;
  final bool applied;

  const AssignmentChangeResult({
    required this.evaluation,
    required this.applied,
  });

  @override
  List<Object?> get props => [evaluation, applied];
}
