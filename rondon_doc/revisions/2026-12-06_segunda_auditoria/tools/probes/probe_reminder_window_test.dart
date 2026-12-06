// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';

import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/notifications/domain/reminder_schedule.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';

void main() {
  const builder = ReminderScheduleBuilder();
  const template = ShiftTemplateEntity(
    id: 'tpl',
    name: 'Turno',
    startTime: '20:00',
    endTime: '00:00',
    allowedGender: AllowedGenderPolicy.mixed,
    targetQuota: 1,
    minActiveProfiles: 1,
    displayOrder: 1,
    isActive: true,
  );
  const neighbor = NeighborEntity(
    id: 'n1',
    fullName: 'Ana',
    gender: Gender.female,
    operationalProfile: OperationalProfile.active,
    balance: 0,
    isActive: true,
  );

  ScheduledShiftEntity shift(String id, DateTime date) => ScheduledShiftEntity(
    id: id,
    date: date,
    shiftTemplateId: 'tpl',
    template: template,
    status: ShiftStatus.planificado,
    assignments: [
      ShiftAssignmentEntity(
        id: 'a-$id',
        scheduledShiftId: id,
        neighborId: 'n1',
        neighbor: neighbor,
        isSubstitute: false,
        attendanceStatus: AttendanceStatus.pendiente,
        effectiveOperationalProfile: OperationalProfile.active,
        balanceImpacted: false,
      ),
    ],
  );

  test('PROBE: seven morning and seven evening reminders are scheduled', () {
    final now = DateTime(2026, 12, 5, 7);
    final shifts = [
      for (var offset = 0; offset < 7; offset++)
        shift('s$offset', DateTime(2026, 12, 5 + offset)),
    ];

    final requests = builder.build(
      now: now,
      shifts: shifts,
      pendingAuditCount: 1,
      morningTime: '08:00',
      eveningTime: '20:00',
      morningEnabled: true,
      eveningEnabled: true,
    );

    final mornings = requests
        .where((request) => request.id % 10 == 1)
        .map((request) => request.scheduledAt)
        .toList();
    final evenings = requests
        .where((request) => request.id % 10 == 2)
        .map((request) => request.scheduledAt)
        .toList();
    print('REMINDERS total=${requests.length} mornings=$mornings evenings=$evenings');
    expect(mornings.length, 7);
    expect(evenings.length, 7);
  });
}
