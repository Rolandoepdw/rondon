import 'package:flutter_test/flutter_test.dart';

import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/notifications/domain/reminder_schedule.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';

void main() {
  const builder = ReminderScheduleBuilder();
  final template = ShiftTemplateEntity(
    id: 'tpl',
    name: 'Turno',
    startTime: '20:00',
    endTime: '00:00',
    allowedGender: AllowedGenderPolicy.mixed,
    targetQuota: 2,
    minActiveProfiles: 1,
    displayOrder: 1,
    isActive: true,
  );
  final morningTemplate = ShiftTemplateEntity(
    id: 'tpl-morning',
    name: 'Madrugada',
    startTime: '00:00',
    endTime: '04:00',
    allowedGender: AllowedGenderPolicy.mixed,
    targetQuota: 2,
    minActiveProfiles: 1,
    displayOrder: 2,
    isActive: true,
  );
  final neighbor = NeighborEntity(
    id: 'n1',
    fullName: 'Ana',
    gender: Gender.female,
    operationalProfile: OperationalProfile.active,
    balance: 0,
    isActive: true,
  );

  ScheduledShiftEntity shift(
    String id,
    DateTime date, {
    ShiftTemplateEntity? templateOverride,
    ShiftStatus status = ShiftStatus.planificado,
  }) {
    final effectiveTemplate = templateOverride ?? template;
    return ScheduledShiftEntity(
      id: id,
      date: date,
      shiftTemplateId: effectiveTemplate.id,
      template: effectiveTemplate,
      status: status,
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
  }

  test('builds morning and evening reminders in chronological order', () {
    final now = DateTime(2026, 12, 5, 7);
    final today = DateTime(2026, 12, 5);
    final tomorrow = DateTime(2026, 12, 6);

    final requests = builder.build(
      now: now,
      shifts: [shift('s1', today), shift('s2', tomorrow)],
      pendingAuditCount: 2,
      morningTime: '08:00',
      eveningTime: '20:00',
      morningEnabled: true,
      eveningEnabled: true,
    );

    expect(requests.length, 9);
    expect(requests[0].scheduledAt, DateTime(2026, 12, 5, 8));
    expect(requests[0].body, contains('2 guardias'));
    expect(requests[1].scheduledAt, DateTime(2026, 12, 5, 20));
    expect(requests[2].scheduledAt, DateTime(2026, 12, 6, 8));
    expect(requests[3].scheduledAt, DateTime(2026, 12, 6, 20));
    expect(requests[1].body, contains('Ana'));
    expect(
      requests.map((request) => request.id).toSet().length,
      requests.length,
    );
  });

  test('skips reminders that already passed today', () {
    final requests = builder.build(
      now: DateTime(2026, 12, 5, 21),
      shifts: [shift('s1', DateTime(2026, 12, 5))],
      pendingAuditCount: 1,
      morningTime: '08:00',
      eveningTime: '20:00',
      morningEnabled: true,
      eveningEnabled: true,
    );

    expect(requests.length, 6);
    expect(requests.every((request) => request.scheduledAt.hour == 8), true);
    expect(
      requests.every(
        (request) => request.scheduledAt.isAfter(DateTime(2026, 12, 5, 21)),
      ),
      true,
    );
  });

  test('respects disabled reminders and empty data', () {
    final requests = builder.build(
      now: DateTime(2026, 12, 5, 7),
      shifts: [shift('s1', DateTime(2026, 12, 5))],
      pendingAuditCount: 1,
      morningTime: '08:00',
      eveningTime: '20:00',
      morningEnabled: false,
      eveningEnabled: false,
    );

    expect(requests, isEmpty);

    final noAudits = builder.build(
      now: DateTime(2026, 12, 5, 7),
      shifts: [],
      pendingAuditCount: 0,
      morningTime: '08:00',
      eveningTime: '20:00',
      morningEnabled: true,
      eveningEnabled: true,
    );
    expect(noAudits, isEmpty);
  });

  test('evening reminder ignores ended morning and audited shifts', () {
    final day = DateTime(2026, 12, 5);
    final onlyMorning = builder.build(
      now: DateTime(2026, 12, 5, 7),
      shifts: [shift('m1', day, templateOverride: morningTemplate)],
      pendingAuditCount: 0,
      morningTime: '08:00',
      eveningTime: '20:00',
      morningEnabled: true,
      eveningEnabled: true,
    );
    expect(onlyMorning, isEmpty);

    final onlyAudited = builder.build(
      now: DateTime(2026, 12, 5, 7),
      shifts: [shift('a1', day, status: ShiftStatus.auditado)],
      pendingAuditCount: 0,
      morningTime: '08:00',
      eveningTime: '20:00',
      morningEnabled: true,
      eveningEnabled: true,
    );
    expect(onlyAudited, isEmpty);

    final auditedWithPendingAudits = builder.build(
      now: DateTime(2026, 12, 5, 7),
      shifts: [shift('a1', day, status: ShiftStatus.auditado)],
      pendingAuditCount: 1,
      morningTime: '08:00',
      eveningTime: '20:00',
      morningEnabled: true,
      eveningEnabled: true,
    );
    expect(auditedWithPendingAudits.length, 7);
    expect(
      auditedWithPendingAudits.every(
        (request) => request.scheduledAt.hour == 8,
      ),
      true,
    );

    final mixed = builder.build(
      now: DateTime(2026, 12, 5, 7),
      shifts: [
        shift('m1', day, templateOverride: morningTemplate),
        shift('a1', day, status: ShiftStatus.auditado),
        shift('n1', day),
      ],
      pendingAuditCount: 0,
      morningTime: '08:00',
      eveningTime: '20:00',
      morningEnabled: true,
      eveningEnabled: true,
    );
    expect(mixed.length, 1);
    expect(mixed.single.scheduledAt, DateTime(2026, 12, 5, 20));
    expect(mixed.single.body, contains('Ana'));
  });

  test('stable ids distinguish date and reminder kind', () {
    final day = DateTime(2026, 12, 5);
    expect(
      reminderId(day, morning: true),
      isNot(reminderId(day, morning: false)),
    );
    final nextDay = DateTime(2026, 12, 6);
    expect(
      reminderId(day, morning: true),
      isNot(reminderId(nextDay, morning: true)),
    );
  });
}
