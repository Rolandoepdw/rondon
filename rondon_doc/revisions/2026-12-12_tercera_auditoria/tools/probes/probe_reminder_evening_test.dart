// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';

import 'package:rondon/features/notifications/domain/reminder_schedule.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';

void main() {
  const builder = ReminderScheduleBuilder();

  ScheduledShiftEntity shift({
    required String id,
    required String start,
    required String end,
    required DateTime date,
    required ShiftStatus status,
  }) {
    final template = ShiftTemplateEntity(
      id: 'tpl-$start',
      name: 'Turno $start',
      startTime: start,
      endTime: end,
      allowedGender: AllowedGenderPolicy.mixed,
      targetQuota: 1,
      minActiveProfiles: 1,
      displayOrder: 1,
      isActive: true,
    );
    return ScheduledShiftEntity(
      id: id,
      date: date,
      shiftTemplateId: template.id,
      template: template,
      status: status,
    );
  }

  List<String> afternoon(DateTime day, List<ScheduledShiftEntity> shifts) {
    return builder
        .build(
          now: DateTime(2026, 12, 12, 10),
          shifts: shifts,
          pendingAuditCount: 0,
          morningTime: '08:00',
          eveningTime: '20:00',
          morningEnabled: false,
          eveningEnabled: true,
        )
        .map((r) => '${r.id}:${r.scheduledAt}:${r.body}')
        .toList();
  }

  test('PROBE: evening reminders ignore start/end and audit status', () {
    final day = DateTime(2026, 12, 12);

    final ended = afternoon(day, [
      shift(
        id: 'early',
        start: '00:00',
        end: '04:00',
        date: day,
        status: ShiftStatus.planificado,
      ),
    ]);
    print('EVENING ended_morning=$ended');

    final audited = afternoon(day, [
      shift(
        id: 'audited',
        start: '20:00',
        end: '00:00',
        date: day,
        status: ShiftStatus.auditado,
      ),
    ]);
    print('EVENING audited_only=$audited');

    final overnight = afternoon(day, [
      shift(
        id: 'night',
        start: '20:00',
        end: '00:00',
        date: day,
        status: ShiftStatus.planificado,
      ),
    ]);
    print('EVENING overnight=$overnight');
  });
}
