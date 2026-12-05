import 'package:uuid/uuid.dart';

import 'package:rondon/features/neighbors/domain/entities/base_squad.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';

/// Pure planning engine. It receives everything it needs and returns the shifts
/// that should be created. No database, no Flutter, no clock.
class SchedulePlanner {
  static const _uuid = Uuid();

  List<ScheduledShiftEntity> plan({
    required DateTime startDate,
    required DateTime endDate,
    required List<ShiftTemplateEntity> templates,
    required List<BaseSquadEntity> squads,
    required List<NeighborEntity> neighbors,
    required int minDaysBetweenShifts,
    required Set<String> existingShiftKeys,
    required Map<String, List<DateTime>> existingWorkDates,
    Set<String> excludedShiftKeys = const <String>{},
  }) {
    final activeNeighbors = neighbors.where((n) => n.isActive).toList();
    final neighborsById = {
      for (final neighbor in activeNeighbors) neighbor.id: neighbor,
    };
    final workingDates = <String, List<DateTime>>{
      for (final entry in existingWorkDates.entries)
        entry.key: [...entry.value],
    };
    final squadRotation = <String, int>{
      for (final template in templates) template.id: 0,
    };
    final generated = <ScheduledShiftEntity>[];

    final usableSquads = squads
        .where(
          (squad) => squad.members.any(
            (member) => neighborsById.containsKey(member.id),
          ),
        )
        .toList();

    for (
      var date = _dateOnly(startDate);
      !date.isAfter(_dateOnly(endDate));
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      for (final template in templates) {
        if (existingShiftKeys.contains(_shiftKey(date, template.id))) continue;
        if (excludedShiftKeys.contains(_shiftKey(date, template.id))) continue;

        final shiftId = _uuid.v4();
        final assignments = <ShiftAssignmentEntity>[];
        final assignedIds = <String>{};
        final quota = template.targetQuota;
        final minActive = template.minActiveProfiles.clamp(0, quota);

        _tryAssignSquad(
          shiftId: shiftId,
          date: date,
          template: template,
          quota: quota,
          minActive: minActive,
          squads: usableSquads,
          neighborsById: neighborsById,
          workingDates: workingDates,
          minDays: minDaysBetweenShifts,
          squadRotation: squadRotation,
          assignments: assignments,
          assignedIds: assignedIds,
        );

        _fillVacancies(
          shiftId: shiftId,
          date: date,
          template: template,
          quota: quota,
          minActive: minActive,
          neighbors: activeNeighbors,
          workingDates: workingDates,
          minDays: minDaysBetweenShifts,
          assignments: assignments,
          assignedIds: assignedIds,
        );

        _enforceSecurity(
          shiftId: shiftId,
          date: date,
          template: template,
          minActive: minActive,
          neighbors: activeNeighbors,
          workingDates: workingDates,
          minDays: minDaysBetweenShifts,
          assignments: assignments,
          assignedIds: assignedIds,
        );

        for (final assignment in assignments) {
          workingDates.putIfAbsent(assignment.neighborId, () => []).add(date);
        }

        final activeCount = assignments
            .where(
              (a) => a.effectiveOperationalProfile == OperationalProfile.active,
            )
            .length;
        final isComplete =
            assignments.length >= quota && activeCount >= minActive;

        generated.add(
          ScheduledShiftEntity(
            id: shiftId,
            date: date,
            shiftTemplateId: template.id,
            template: template,
            status: isComplete
                ? ShiftStatus.planificado
                : ShiftStatus.deficitOperativo,
            assignments: assignments,
          ),
        );
      }
    }

    return generated;
  }

  void _tryAssignSquad({
    required String shiftId,
    required DateTime date,
    required ShiftTemplateEntity template,
    required int quota,
    required int minActive,
    required List<BaseSquadEntity> squads,
    required Map<String, NeighborEntity> neighborsById,
    required Map<String, List<DateTime>> workingDates,
    required int minDays,
    required Map<String, int> squadRotation,
    required List<ShiftAssignmentEntity> assignments,
    required Set<String> assignedIds,
  }) {
    final eligibleSquads = squads
        .where(
          (squad) =>
              squad.shiftTemplateId == null ||
              squad.shiftTemplateId == template.id,
        )
        .toList();
    if (eligibleSquads.isEmpty) return;

    final startIndex = squadRotation[template.id] ?? 0;
    for (var offset = 0; offset < eligibleSquads.length; offset++) {
      final index = (startIndex + offset) % eligibleSquads.length;
      final squad = eligibleSquads[index];
      final candidates = squad.members
          .map((member) => neighborsById[member.id])
          .whereType<NeighborEntity>()
          .where((neighbor) => _canServe(neighbor, template))
          .where((neighbor) => !assignedIds.contains(neighbor.id))
          .where(
            (neighbor) => _passesRest(neighbor.id, date, minDays, workingDates),
          )
          .map(
            (neighbor) =>
                _Candidate(neighbor, _effectiveProfile(neighbor, template)),
          )
          .toList();

      if (candidates.isEmpty) continue;

      candidates.sort(
        (a, b) =>
            _compareCandidates(a, b, date, workingDates, activeFirst: true),
      );
      for (final candidate in candidates.take(quota)) {
        assignments.add(_assignment(shiftId, candidate));
        assignedIds.add(candidate.neighbor.id);
      }
      squadRotation[template.id] = (index + 1) % eligibleSquads.length;
      return;
    }
  }

  void _fillVacancies({
    required String shiftId,
    required DateTime date,
    required ShiftTemplateEntity template,
    required int quota,
    required int minActive,
    required List<NeighborEntity> neighbors,
    required Map<String, List<DateTime>> workingDates,
    required int minDays,
    required List<ShiftAssignmentEntity> assignments,
    required Set<String> assignedIds,
  }) {
    final vacancies = quota - assignments.length;
    if (vacancies <= 0) return;

    final activeCount = assignments
        .where(
          (a) => a.effectiveOperationalProfile == OperationalProfile.active,
        )
        .length;
    final candidates =
        neighbors
            .where((neighbor) => !assignedIds.contains(neighbor.id))
            .where((neighbor) => _canServe(neighbor, template))
            .where(
              (neighbor) =>
                  _passesRest(neighbor.id, date, minDays, workingDates),
            )
            .map(
              (neighbor) =>
                  _Candidate(neighbor, _effectiveProfile(neighbor, template)),
            )
            .toList()
          ..sort(
            (a, b) => _compareCandidates(
              a,
              b,
              date,
              workingDates,
              activeFirst: activeCount < minActive,
            ),
          );

    for (final candidate in candidates.take(vacancies)) {
      assignments.add(_assignment(shiftId, candidate));
      assignedIds.add(candidate.neighbor.id);
    }
  }

  void _enforceSecurity({
    required String shiftId,
    required DateTime date,
    required ShiftTemplateEntity template,
    required int minActive,
    required List<NeighborEntity> neighbors,
    required Map<String, List<DateTime>> workingDates,
    required int minDays,
    required List<ShiftAssignmentEntity> assignments,
    required Set<String> assignedIds,
  }) {
    var activeCount = assignments
        .where(
          (a) => a.effectiveOperationalProfile == OperationalProfile.active,
        )
        .length;
    if (activeCount >= minActive) return;

    final replacements =
        neighbors
            .where((neighbor) => !assignedIds.contains(neighbor.id))
            .where((neighbor) => _canServe(neighbor, template))
            .where(
              (neighbor) =>
                  _effectiveProfile(neighbor, template) ==
                  OperationalProfile.active,
            )
            .where(
              (neighbor) =>
                  _passesRest(neighbor.id, date, minDays, workingDates),
            )
            .map((neighbor) => _Candidate(neighbor, OperationalProfile.active))
            .toList()
          ..sort(
            (a, b) => _compareCandidates(
              a,
              b,
              date,
              workingDates,
              activeFirst: false,
            ),
          );

    for (final candidate in replacements) {
      if (activeCount >= minActive) break;

      final supportIndex = assignments.indexWhere(
        (assignment) =>
            assignment.effectiveOperationalProfile ==
            OperationalProfile.support,
      );
      if (supportIndex == -1) break;

      final removed = assignments.removeAt(supportIndex);
      assignedIds.remove(removed.neighborId);
      assignments.add(_assignment(shiftId, candidate));
      assignedIds.add(candidate.neighbor.id);
      activeCount++;
    }
  }

  ShiftAssignmentEntity _assignment(String shiftId, _Candidate candidate) {
    return ShiftAssignmentEntity(
      id: _uuid.v4(),
      scheduledShiftId: shiftId,
      neighborId: candidate.neighbor.id,
      neighbor: candidate.neighbor,
      isSubstitute: false,
      attendanceStatus: AttendanceStatus.pendiente,
      effectiveOperationalProfile: candidate.profile,
      balanceImpacted: false,
    );
  }

  bool _canServe(NeighborEntity neighbor, ShiftTemplateEntity template) {
    switch (template.allowedGender) {
      case AllowedGenderPolicy.femaleOnly:
        return neighbor.gender == Gender.female;
      case AllowedGenderPolicy.maleOnly:
      case AllowedGenderPolicy.mixed:
        return true;
    }
  }

  OperationalProfile _effectiveProfile(
    NeighborEntity neighbor,
    ShiftTemplateEntity template,
  ) {
    if (template.allowedGender == AllowedGenderPolicy.maleOnly &&
        neighbor.gender == Gender.female) {
      return OperationalProfile.support;
    }
    return neighbor.operationalProfile;
  }

  bool _passesRest(
    String neighborId,
    DateTime date,
    int minDays,
    Map<String, List<DateTime>> workingDates,
  ) {
    final dates = workingDates[neighborId];
    if (dates == null || dates.isEmpty) return true;
    return dates.every(
      (workedDate) => _daysBetween(workedDate, date).abs() > minDays,
    );
  }

  int _compareCandidates(
    _Candidate a,
    _Candidate b,
    DateTime date,
    Map<String, List<DateTime>> workingDates, {
    required bool activeFirst,
  }) {
    if (activeFirst && a.profile != b.profile) {
      return a.profile == OperationalProfile.active ? -1 : 1;
    }
    if (a.neighbor.balance != b.neighbor.balance) {
      return a.neighbor.balance.compareTo(b.neighbor.balance);
    }

    final lastA = _lastDateBefore(a.neighbor.id, date, workingDates);
    final lastB = _lastDateBefore(b.neighbor.id, date, workingDates);
    if (lastA != lastB) {
      if (lastA == null) return -1;
      if (lastB == null) return 1;
      return lastA.compareTo(lastB);
    }

    return a.neighbor.fullName.compareTo(b.neighbor.fullName);
  }

  DateTime? _lastDateBefore(
    String neighborId,
    DateTime date,
    Map<String, List<DateTime>> workingDates,
  ) {
    final dates = workingDates[neighborId];
    if (dates == null) return null;
    return dates
        .where((workedDate) => workedDate.isBefore(date))
        .fold<DateTime?>(null, (latest, workedDate) {
          if (latest == null || workedDate.isAfter(latest)) return workedDate;
          return latest;
        });
  }

  int _daysBetween(DateTime a, DateTime b) {
    final utcA = DateTime.utc(a.year, a.month, a.day);
    final utcB = DateTime.utc(b.year, b.month, b.day);
    return utcB.difference(utcA).inDays;
  }

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  String _shiftKey(DateTime date, String templateId) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}|$templateId';
}

class _Candidate {
  final NeighborEntity neighbor;
  final OperationalProfile profile;

  const _Candidate(this.neighbor, this.profile);
}
