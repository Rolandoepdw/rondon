import 'package:equatable/equatable.dart';

import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';

/// A notification ready to be handed to the platform scheduler.
class ReminderRequest extends Equatable {
  final int id;
  final DateTime scheduledAt;
  final String title;
  final String body;
  final String payload;

  const ReminderRequest({
    required this.id,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.payload,
  });

  @override
  List<Object?> get props => [id, scheduledAt, title, body, payload];
}

/// Stable notification id for a date and reminder kind.
int reminderId(DateTime date, {required bool morning}) {
  final day = date.year * 10000 + date.month * 100 + date.day;
  return day * 10 + (morning ? 1 : 2);
}

/// Pure planning of the next reminders. It does not touch Flutter or the
/// platform: the service converts the returned local times to UTC instants,
/// which keeps DST handling in the OS calendar.
class ReminderScheduleBuilder {
  const ReminderScheduleBuilder();

  List<ReminderRequest> build({
    required DateTime now,
    required List<ScheduledShiftEntity> shifts,
    required int pendingAuditCount,
    required String morningTime,
    required String eveningTime,
    required bool morningEnabled,
    required bool eveningEnabled,
    int days = 7,
  }) {
    final requests = <ReminderRequest>[];
    final today = DateTime(now.year, now.month, now.day);
    final morning = _parseTime(morningTime, fallbackHour: 8);
    final evening = _parseTime(eveningTime, fallbackHour: 20);

    if (morningEnabled && pendingAuditCount > 0) {
      for (var offset = 0; offset < days; offset++) {
        final day = DateTime(today.year, today.month, today.day + offset);
        final at = DateTime(
          day.year,
          day.month,
          day.day,
          morning.$1,
          morning.$2,
        );
        if (!at.isAfter(now)) continue;
        requests.add(
          ReminderRequest(
            id: reminderId(day, morning: true),
            scheduledAt: at,
            title: 'Auditorías pendientes',
            body: offset == 0
                ? (pendingAuditCount == 1
                      ? 'Tienes 1 guardia pasada por cerrar.'
                      : 'Tienes $pendingAuditCount guardias pasadas por cerrar.')
                : 'Revisa si tienes guardias pasadas por cerrar.',
            payload: 'audits',
          ),
        );
      }
    }

    if (eveningEnabled) {
      for (var offset = 0; offset < days; offset++) {
        final day = DateTime(today.year, today.month, today.day + offset);
        final at = DateTime(
          day.year,
          day.month,
          day.day,
          evening.$1,
          evening.$2,
        );
        if (!at.isAfter(now)) continue;

        final dayShifts = shifts
            .where((shift) => _isSameDay(shift.date, day))
            .where((shift) => shift.status != ShiftStatus.auditado)
            .where((shift) => shift.endsAt.isAfter(at))
            .toList();
        if (dayShifts.isEmpty) continue;

        final names = <String>{};
        for (final shift in dayShifts) {
          for (final assignment in shift.effectiveAssignments) {
            final name = assignment.neighbor?.fullName;
            if (name != null && name.isNotEmpty) names.add(name);
          }
        }
        final body = names.isEmpty
            ? 'Hay guardia planificada, pero aún no tiene asignaciones.'
            : 'Hoy rondan: ${names.join(', ')}.';
        requests.add(
          ReminderRequest(
            id: reminderId(day, morning: false),
            scheduledAt: at,
            title: 'Guardia de esta noche',
            body: body,
            payload: 'home',
          ),
        );
      }
    }

    requests.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return requests;
  }

  (int, int) _parseTime(String value, {required int fallbackHour}) {
    final parts = value.split(':');
    final hour = int.tryParse(parts.first) ?? fallbackHour;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return (hour.clamp(0, 23), minute.clamp(0, 59));
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
