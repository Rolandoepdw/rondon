import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/notifications/data/reminder_coordinator.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_repository.dart';
import 'package:rondon/features/shifts/domain/usecases/audit_shift_attendance.dart';
import 'package:rondon/features/shifts/domain/usecases/execute_substitution.dart';
import 'package:rondon/features/shifts/domain/usecases/generate_cycle_schedule.dart';
import 'package:rondon/features/shifts/domain/usecases/get_replacement_candidates.dart';

/// One shift state shared by the dashboard, the calendar and the replacement
/// sheet. Each view owns its own slice so opening the calendar can never
/// overwrite "today" or the pending-audit list.
class ShiftsState extends Equatable {
  final List<ScheduledShiftEntity> todayShifts;
  final List<ScheduledShiftEntity> rangeShifts;
  final List<ScheduledShiftEntity> pendingAuditShifts;

  /// Paginated slice owned by the "Ver todas" bottom sheet. Dashboard reloads
  /// only replace [pendingAuditShifts], so an in-flight dashboard refresh
  /// cannot truncate or shift the sheet's accumulated pages.
  final List<ScheduledShiftEntity> pendingSheetShifts;
  final int pendingAuditTotal;
  final List<NeighborCandidate> replacementCandidates;
  final bool dashboardLoading;
  final bool rangeLoading;
  final bool candidatesLoading;
  final DateTime? rangeStart;
  final DateTime? rangeEnd;
  final String? replacementShiftId;
  final String? errorMessage;
  final String? successMessage;

  const ShiftsState({
    this.todayShifts = const [],
    this.rangeShifts = const [],
    this.pendingAuditShifts = const [],
    this.pendingSheetShifts = const [],
    this.pendingAuditTotal = 0,
    this.replacementCandidates = const [],
    this.dashboardLoading = false,
    this.rangeLoading = false,
    this.candidatesLoading = false,
    this.rangeStart,
    this.rangeEnd,
    this.replacementShiftId,
    this.errorMessage,
    this.successMessage,
  });

  bool get isLoading => dashboardLoading || rangeLoading || candidatesLoading;
  bool get hasPendingAudit => pendingAuditShifts.isNotEmpty;

  ShiftsState copyWith({
    List<ScheduledShiftEntity>? todayShifts,
    List<ScheduledShiftEntity>? rangeShifts,
    List<ScheduledShiftEntity>? pendingAuditShifts,
    List<ScheduledShiftEntity>? pendingSheetShifts,
    int? pendingAuditTotal,
    List<NeighborCandidate>? replacementCandidates,
    bool? dashboardLoading,
    bool? rangeLoading,
    bool? candidatesLoading,
    DateTime? rangeStart,
    DateTime? rangeEnd,
    String? replacementShiftId,
    String? errorMessage,
    String? successMessage,
    bool clearError = false,
    bool clearSuccess = false,
    bool clearCandidates = false,
  }) {
    return ShiftsState(
      todayShifts: todayShifts ?? this.todayShifts,
      rangeShifts: rangeShifts ?? this.rangeShifts,
      pendingAuditShifts: pendingAuditShifts ?? this.pendingAuditShifts,
      pendingSheetShifts: pendingSheetShifts ?? this.pendingSheetShifts,
      pendingAuditTotal: pendingAuditTotal ?? this.pendingAuditTotal,
      replacementCandidates: clearCandidates
          ? const []
          : (replacementCandidates ?? this.replacementCandidates),
      dashboardLoading: dashboardLoading ?? this.dashboardLoading,
      rangeLoading: rangeLoading ?? this.rangeLoading,
      candidatesLoading: candidatesLoading ?? this.candidatesLoading,
      rangeStart: rangeStart ?? this.rangeStart,
      rangeEnd: rangeEnd ?? this.rangeEnd,
      replacementShiftId:
          replacementShiftId ??
          (clearCandidates ? null : this.replacementShiftId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      successMessage: clearSuccess
          ? null
          : (successMessage ?? this.successMessage),
    );
  }

  @override
  List<Object?> get props => [
    todayShifts,
    rangeShifts,
    pendingAuditShifts,
    pendingSheetShifts,
    pendingAuditTotal,
    replacementCandidates,
    dashboardLoading,
    rangeLoading,
    candidatesLoading,
    rangeStart,
    rangeEnd,
    replacementShiftId,
    errorMessage,
    successMessage,
  ];

  @override
  String toString() =>
      'ShiftsState(today: ${todayShifts.length}, range: ${rangeShifts.length}, '
      'pending: ${pendingAuditShifts.length}, sheetPending: '
      '${pendingSheetShifts.length}, dashboardLoading: $dashboardLoading, '
      'rangeLoading: $rangeLoading, candidatesLoading: $candidatesLoading)';
}

class ShiftsCubit extends Cubit<ShiftsState> {
  final IShiftRepository repository;
  final GenerateCycleSchedule generateCycleSchedule;
  final AuditShiftAttendance auditShiftAttendance;
  final ExecuteSubstitution executeSubstitution;
  final GetReplacementCandidates getReplacementCandidates;
  final ReminderCoordinator? reminderCoordinator;
  int _dashboardRequest = 0;
  int _pendingRequest = 0;
  int _rangeRequest = 0;
  int _replacementRequest = 0;

  ShiftsCubit({
    required this.repository,
    required this.generateCycleSchedule,
    required this.auditShiftAttendance,
    required this.executeSubstitution,
    required this.getReplacementCandidates,
    this.reminderCoordinator,
  }) : super(const ShiftsState());

  Future<void> loadDashboard() async {
    final request = ++_dashboardRequest;
    emit(state.copyWith(dashboardLoading: true, clearError: true));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final todayResult = await repository.getShiftsByDateRange(today, today);
    final pendingResult = await repository.getPendingAudits(limit: 7);
    if (request != _dashboardRequest || isClosed) return;

    if (todayResult.isLeft()) {
      emit(
        state.copyWith(
          dashboardLoading: false,
          errorMessage: todayResult.fold(
            (failure) => failure.message,
            (_) => null,
          ),
        ),
      );
      return;
    }
    if (pendingResult.isLeft()) {
      emit(
        state.copyWith(
          dashboardLoading: false,
          errorMessage: pendingResult.fold(
            (failure) => failure.message,
            (_) => null,
          ),
        ),
      );
      return;
    }

    final todayShifts = todayResult.getOrElse(() => []);
    final pendingPage = pendingResult.getOrElse(
      () => const PendingAuditPage(shifts: [], total: 0),
    );

    emit(
      state.copyWith(
        dashboardLoading: false,
        todayShifts: todayShifts,
        pendingAuditShifts: pendingPage.shifts,
        pendingAuditTotal: pendingPage.total,
        clearError: true,
      ),
    );
  }

  Future<void> loadPendingAudits({
    int limit = 100,
    int offset = 0,
    bool append = false,
  }) async {
    final request = ++_pendingRequest;
    final result = await repository.getPendingAudits(
      limit: limit,
      offset: offset,
    );
    if (request != _pendingRequest || isClosed) return;
    result.fold(
      (failure) => emit(state.copyWith(errorMessage: failure.message)),
      (page) {
        final merged = <ScheduledShiftEntity>[
          if (append) ...state.pendingSheetShifts,
          ...page.shifts,
        ];
        final seen = <String>{};
        final unique = <ScheduledShiftEntity>[];
        for (final shift in merged) {
          if (seen.add(shift.id)) unique.add(shift);
        }
        emit(
          state.copyWith(
            pendingAuditShifts: unique,
            pendingSheetShifts: unique,
            pendingAuditTotal: page.total,
            clearError: true,
          ),
        );
      },
    );
  }

  Future<void> loadRange(DateTime start, DateTime end) async {
    final request = ++_rangeRequest;
    emit(
      state.copyWith(
        rangeLoading: true,
        rangeStart: start,
        rangeEnd: end,
        clearError: true,
      ),
    );

    final result = await repository.getShiftsByDateRange(start, end);
    if (request != _rangeRequest || isClosed) return;
    result.fold(
      (failure) => emit(
        state.copyWith(rangeLoading: false, errorMessage: failure.message),
      ),
      (shifts) => emit(
        state.copyWith(
          rangeLoading: false,
          rangeShifts: shifts,
          clearError: true,
        ),
      ),
    );
  }

  bool _generating = false;

  Future<void> generateShiftsRange(DateTime startDate, DateTime endDate) async {
    if (_generating) return;
    _generating = true;
    try {
      emit(
        state.copyWith(
          rangeLoading: true,
          clearError: true,
          clearSuccess: true,
        ),
      );
      final result = await generateCycleSchedule(
        GenerateParams(startDate: startDate, endDate: endDate),
      );

      await result.fold(
        (failure) async => emit(
          state.copyWith(rangeLoading: false, errorMessage: failure.message),
        ),
        (_) async {
          final formatter = DateFormat('d MMM', 'es_ES');
          emit(
            state.copyWith(
              rangeLoading: false,
              successMessage:
                  'Planificación lista del ${formatter.format(startDate)} al ${formatter.format(endDate)}.',
            ),
          );
          await loadRange(startDate, endDate);
          await loadDashboard();
          unawaited(reminderCoordinator?.reschedule());
        },
      );
    } finally {
      _generating = false;
    }
  }

  Future<void> auditShift({
    required String shiftId,
    required Map<String, AttendanceStatus> attendanceMap,
    String? notes,
  }) async {
    emit(
      state.copyWith(
        dashboardLoading: true,
        clearError: true,
        clearSuccess: true,
      ),
    );
    final result = await auditShiftAttendance(
      AuditParams(shiftId: shiftId, attendanceMap: attendanceMap, notes: notes),
    );

    await result.fold(
      (failure) async => emit(
        state.copyWith(dashboardLoading: false, errorMessage: failure.message),
      ),
      (_) async {
        emit(
          state.copyWith(
            dashboardLoading: false,
            successMessage:
                'Asistencia auditada. Los balances ya están al día.',
          ),
        );
        await _refreshVisibleSlices();
      },
    );
  }

  Future<void> loadReplacementCandidates({
    required String shiftId,
    required String originalNeighborId,
  }) async {
    final request = ++_replacementRequest;
    emit(
      state.copyWith(
        candidatesLoading: true,
        clearCandidates: true,
        replacementShiftId: shiftId,
        clearError: true,
      ),
    );
    final result = await getReplacementCandidates(
      ReplacementParams(
        shiftId: shiftId,
        originalNeighborId: originalNeighborId,
      ),
    );
    if (request != _replacementRequest || isClosed) return;

    result.fold(
      (failure) => emit(
        state.copyWith(candidatesLoading: false, errorMessage: failure.message),
      ),
      (candidates) => emit(
        state.copyWith(
          candidatesLoading: false,
          replacementCandidates: candidates,
          clearError: true,
        ),
      ),
    );
  }

  Future<void> performSubstitution({
    required String shiftId,
    required String originalNeighborId,
    String? substituteNeighborId,
    required OperationalProfile effectiveProfile,
  }) async {
    if (state.replacementShiftId != null &&
        state.replacementShiftId != shiftId) {
      emit(
        state.copyWith(
          errorMessage:
              'Los candidatos pertenecen a otro turno. Vuelve a abrir la hoja.',
        ),
      );
      return;
    }
    emit(
      state.copyWith(
        candidatesLoading: true,
        clearError: true,
        clearSuccess: true,
      ),
    );
    final result = await executeSubstitution(
      SubstitutionParams(
        shiftId: shiftId,
        originalNeighborId: originalNeighborId,
        substituteNeighborId: substituteNeighborId,
        effectiveProfile: effectiveProfile,
      ),
    );

    await result.fold(
      (failure) async => emit(
        state.copyWith(candidatesLoading: false, errorMessage: failure.message),
      ),
      (_) async {
        final message = substituteNeighborId == null
            ? 'Turno marcado con déficit. El ausente ya tiene su penalización.'
            : 'Sustitución confirmada. El refuerzo está asignado.';
        emit(
          state.copyWith(
            candidatesLoading: false,
            successMessage: message,
            clearCandidates: true,
          ),
        );
        await _refreshVisibleSlices();
      },
    );
  }

  void dismissMessage() {
    if (state.errorMessage == null && state.successMessage == null) return;
    emit(state.copyWith(clearError: true, clearSuccess: true));
  }

  Future<void> refreshAfterChange() async {
    await _refreshVisibleSlices();
  }

  Future<void> refreshAll() async {
    await _refreshVisibleSlices();
  }

  void clearReplacementCandidates() {
    emit(state.copyWith(clearCandidates: true, clearError: true));
  }

  Future<void> _refreshVisibleSlices() async {
    final start = state.rangeStart;
    final end = state.rangeEnd;
    if (start != null && end != null) {
      await loadRange(start, end);
    }
    await loadDashboard();
    unawaited(reminderCoordinator?.reschedule());
  }
}
