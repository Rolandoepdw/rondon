import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/neighbors/domain/repositories/neighbor_repository.dart';
import 'package:rondon/features/shifts/domain/entities/assignment_change.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_repository.dart';

class ShiftEditorState extends Equatable {
  final List<ScheduledShiftEntity> targets;
  final List<NeighborEntity> neighbors;
  final AssignmentChangeEvaluation? evaluation;
  final bool loadingTargets;
  final bool loadingNeighbors;
  final bool evaluating;
  final bool applying;
  final bool applied;
  final String? errorMessage;

  const ShiftEditorState({
    this.targets = const [],
    this.neighbors = const [],
    this.evaluation,
    this.loadingTargets = false,
    this.loadingNeighbors = false,
    this.evaluating = false,
    this.applying = false,
    this.applied = false,
    this.errorMessage,
  });

  ShiftEditorState copyWith({
    List<ScheduledShiftEntity>? targets,
    List<NeighborEntity>? neighbors,
    AssignmentChangeEvaluation? evaluation,
    bool? loadingTargets,
    bool? loadingNeighbors,
    bool? evaluating,
    bool? applying,
    bool? applied,
    String? errorMessage,
    bool clearEvaluation = false,
    bool clearError = false,
  }) {
    return ShiftEditorState(
      targets: targets ?? this.targets,
      neighbors: neighbors ?? this.neighbors,
      evaluation: clearEvaluation ? null : (evaluation ?? this.evaluation),
      loadingTargets: loadingTargets ?? this.loadingTargets,
      loadingNeighbors: loadingNeighbors ?? this.loadingNeighbors,
      evaluating: evaluating ?? this.evaluating,
      applying: applying ?? this.applying,
      applied: applied ?? this.applied,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
    targets,
    neighbors,
    evaluation,
    loadingTargets,
    loadingNeighbors,
    evaluating,
    applying,
    applied,
    errorMessage,
  ];
}

class ShiftEditorCubit extends Cubit<ShiftEditorState> {
  final IShiftRepository shiftRepository;
  final INeighborRepository neighborRepository;

  ShiftEditorCubit({
    required this.shiftRepository,
    required this.neighborRepository,
  }) : super(const ShiftEditorState());

  Future<void> loadTargets(DateTime start, DateTime end) async {
    _safeEmit(state.copyWith(loadingTargets: true, clearError: true));
    final result = await shiftRepository.getShiftsByDateRange(start, end);
    result.fold(
      (failure) => _safeEmit(
        state.copyWith(loadingTargets: false, errorMessage: failure.message),
      ),
      (shifts) => _safeEmit(
        state.copyWith(
          loadingTargets: false,
          targets: shifts,
          clearError: true,
        ),
      ),
    );
  }

  Future<void> loadNeighbors() async {
    _safeEmit(state.copyWith(loadingNeighbors: true, clearError: true));
    final result = await neighborRepository.getAllNeighbors(onlyActive: true);
    result.fold(
      (failure) => _safeEmit(
        state.copyWith(loadingNeighbors: false, errorMessage: failure.message),
      ),
      (neighbors) => _safeEmit(
        state.copyWith(
          loadingNeighbors: false,
          neighbors: neighbors,
          clearError: true,
        ),
      ),
    );
  }

  Future<void> evaluate(AssignmentChangeRequest request) async {
    _safeEmit(
      state.copyWith(
        evaluating: true,
        clearEvaluation: true,
        clearError: true,
        applied: false,
      ),
    );
    final result = await shiftRepository.evaluateAssignmentChange(request);
    result.fold(
      (failure) => _safeEmit(
        state.copyWith(evaluating: false, errorMessage: failure.message),
      ),
      (evaluation) =>
          _safeEmit(state.copyWith(evaluating: false, evaluation: evaluation)),
    );
  }

  Future<void> apply(AssignmentChangeRequest request) async {
    _safeEmit(state.copyWith(applying: true, applied: false, clearError: true));
    final result = await shiftRepository.changeAssignment(request);
    result.fold(
      (failure) => _safeEmit(
        state.copyWith(applying: false, errorMessage: failure.message),
      ),
      (changeResult) {
        _safeEmit(
          state.copyWith(
            applying: false,
            applied: changeResult.applied,
            evaluation: changeResult.evaluation,
          ),
        );
      },
    );
  }

  Future<void> reopenAudit(String shiftId, String reason) async {
    _safeEmit(
      state.copyWith(
        applying: true,
        applied: false,
        clearError: true,
        clearEvaluation: true,
      ),
    );
    final result = await shiftRepository.reopenShiftAudit(
      shiftId: shiftId,
      reason: reason,
    );
    result.fold(
      (failure) => _safeEmit(
        state.copyWith(applying: false, errorMessage: failure.message),
      ),
      (_) => _safeEmit(state.copyWith(applying: false, applied: true)),
    );
  }

  Future<void> deleteShift(String shiftId, {String? reason}) async {
    _safeEmit(
      state.copyWith(
        applying: true,
        applied: false,
        clearError: true,
        clearEvaluation: true,
      ),
    );
    final result = await shiftRepository.deleteShift(shiftId, reason: reason);
    result.fold(
      (failure) => _safeEmit(
        state.copyWith(applying: false, errorMessage: failure.message),
      ),
      (_) => _safeEmit(state.copyWith(applying: false, applied: true)),
    );
  }

  void resetPreview() {
    _safeEmit(
      state.copyWith(clearEvaluation: true, clearError: true, applied: false),
    );
  }

  void clearError() => _safeEmit(state.copyWith(clearError: true));

  void _safeEmit(ShiftEditorState next) {
    if (isClosed) return;
    emit(next);
  }
}
