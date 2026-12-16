import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/services/notification_service.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/notifications/data/reminder_coordinator.dart';
import 'package:rondon/features/notifications/domain/reminder_schedule.dart';
import 'package:rondon/features/settings/data/repositories/settings_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';

import '../support/db_harness.dart';
import '../support/shift_fixtures.dart';

class _CapturingNotifications extends NotificationService {
  List<ReminderRequest> captured = const [];

  @override
  Future<void> scheduleAll(List<ReminderRequest> requests) async {
    captured = requests;
  }
}

void main() {
  setUpAll(DbHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late DateTime fakeNow;

  setUp(() async {
    await DbHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    fakeNow = DateTime(2026, 11, 15, 7);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('coordinator schedules tonight and pending audits', () async {
    await insertTemplate(db, 'tpl-1');
    await insertNeighbor(db, 'n1', name: 'Ana');
    await insertShift(db, 'past', '2026-11-14', 'tpl-1');
    await insertAssignment(db, 'a-past', 'past', 'n1', status: 'PENDIENTE');
    await insertShift(db, 'today', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a-today', 'today', 'n1');

    final service = _CapturingNotifications();
    final coordinator = ReminderCoordinator(
      shiftRepository: ShiftRepositoryImpl(
        appDatabase: appDatabase,
        now: () => fakeNow,
      ),
      settingsRepository: SettingsRepositoryImpl(appDatabase: appDatabase),
      notificationService: service,
      now: () => fakeNow,
    );

    await coordinator.reschedule();

    expect(service.captured.length, 8);
    expect(service.captured[0].scheduledAt, DateTime(2026, 11, 15, 8));
    expect(service.captured[0].payload, 'audits');
    expect(service.captured[1].scheduledAt, DateTime(2026, 11, 15, 20));
    expect(service.captured[1].body, contains('Ana'));
    expect(service.captured[6].scheduledAt, DateTime(2026, 11, 20, 8));
    expect(service.captured[7].scheduledAt, DateTime(2026, 11, 21, 8));
  });

  test('rescheduling after auditing removes the evening reminder', () async {
    await insertTemplate(db, 'tpl-1');
    await insertNeighbor(db, 'n1', name: 'Ana');
    await insertShift(db, 'today', '2026-11-15', 'tpl-1');
    await insertAssignment(db, 'a-today', 'today', 'n1');

    final service = _CapturingNotifications();
    final coordinator = ReminderCoordinator(
      shiftRepository: ShiftRepositoryImpl(
        appDatabase: appDatabase,
        now: () => fakeNow,
      ),
      settingsRepository: SettingsRepositoryImpl(appDatabase: appDatabase),
      notificationService: service,
      now: () => fakeNow,
    );

    await coordinator.reschedule();
    expect(
      service.captured.any((request) => request.scheduledAt.hour == 20),
      true,
    );

    await db.update(
      'scheduled_shifts',
      {'status': 'AUDITADO'},
      where: 'id = ?',
      whereArgs: ['today'],
    );
    await coordinator.reschedule();
    expect(
      service.captured.any((request) => request.scheduledAt.hour == 20),
      false,
    );
  });

  test(
    'coordinator clears scheduled reminders when the master switch is off',
    () async {
      await db.update(
        'app_settings',
        {'value': '0'},
        where: 'key = ?',
        whereArgs: ['notifications_enabled'],
      );

      final service = _CapturingNotifications();
      final coordinator = ReminderCoordinator(
        shiftRepository: ShiftRepositoryImpl(
          appDatabase: appDatabase,
          now: () => fakeNow,
        ),
        settingsRepository: SettingsRepositoryImpl(appDatabase: appDatabase),
        notificationService: service,
        now: () => fakeNow,
      );

      await coordinator.reschedule();
      expect(service.captured, isEmpty);
    },
  );
}
