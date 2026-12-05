import 'package:rondon/core/services/notification_service.dart';
import 'package:rondon/features/notifications/domain/reminder_schedule.dart';
import 'package:rondon/features/settings/domain/repositories/settings_repository.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_repository.dart';

/// Loads the current settings and shifts, then hands the next reminders to the
/// platform scheduler. It is intentionally safe to call after any data change:
/// rescheduling replaces the same stable IDs instead of duplicating them.
class ReminderCoordinator {
  final IShiftRepository shiftRepository;
  final ISettingsRepository settingsRepository;
  final NotificationService notificationService;
  final ReminderScheduleBuilder builder;
  final DateTime Function() now;

  ReminderCoordinator({
    required this.shiftRepository,
    required this.settingsRepository,
    required this.notificationService,
    ReminderScheduleBuilder? builder,
    DateTime Function()? now,
  }) : builder = builder ?? ReminderScheduleBuilder(),
       now = now ?? DateTime.now;

  Future<void> reschedule() async {
    final enabled = await settingsRepository.getNotificationsEnabled();
    final masterEnabled = enabled.fold((_) => true, (value) => value);
    if (!masterEnabled) {
      await notificationService.scheduleAll(const []);
      return;
    }

    final morningEnabled =
        (await settingsRepository.getMorningReminderEnabled()).fold(
          (_) => true,
          (value) => value,
        );
    final eveningEnabled =
        (await settingsRepository.getEveningReminderEnabled()).fold(
          (_) => true,
          (value) => value,
        );
    final morningTime = (await settingsRepository.getMorningNotificationTime())
        .fold((_) => '08:00', (value) => value);
    final eveningTime = (await settingsRepository.getEveningNotificationTime())
        .fold((_) => '20:00', (value) => value);

    final clock = now();
    final today = DateTime(clock.year, clock.month, clock.day);
    final end = DateTime(today.year, today.month, today.day + 7);
    final yesterday = DateTime(today.year, today.month, today.day - 1);

    final shiftsResult = await shiftRepository.getShiftsByDateRange(today, end);
    final pastResult = await shiftRepository.getShiftsByDateRange(
      DateTime(2000),
      yesterday,
    );
    final shifts = shiftsResult.fold(
      (_) => const <ScheduledShiftEntity>[],
      (value) => value,
    );
    final pendingAudits = pastResult
        .fold((_) => const <ScheduledShiftEntity>[], (value) => value)
        .where((shift) => shift.status != ShiftStatus.auditado)
        .toList();

    final requests = builder.build(
      now: clock,
      shifts: shifts,
      pendingAudits: pendingAudits,
      morningTime: morningTime,
      eveningTime: eveningTime,
      morningEnabled: morningEnabled,
      eveningEnabled: eveningEnabled,
    );
    await notificationService.scheduleAll(requests);
  }

  Future<bool?> requestPermissions({bool requestExactAlarms = false}) =>
      notificationService.requestPermissions(
        requestExactAlarms: requestExactAlarms,
      );

  Future<void> sendTest() => notificationService.showTestNotification();
}
