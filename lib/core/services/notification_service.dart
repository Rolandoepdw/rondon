import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:rondon/features/notifications/domain/reminder_schedule.dart';

class NotificationService {
  static const _windowsGuid = '7f5c2a8e-3d4b-4f1a-9c6d-2b8e1f0a4c73';
  static const _windowsAumid = 'Rondon.GuardiaVecinal';

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  final StreamController<String> _tapController =
      StreamController<String>.broadcast();

  String? _pendingLaunchPayload;
  bool _initialized = false;
  bool _exactAlarmsAllowed = false;

  Stream<String> get taps => _tapController.stream;

  bool get isInitialized => _initialized;

  Future<void> init() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const linux = LinuxInitializationSettings(defaultActionName: 'Abrir');
    const windows = WindowsInitializationSettings(
      appName: 'Rondón',
      appUserModelId: _windowsAumid,
      guid: _windowsGuid,
    );

    const settings = InitializationSettings(
      android: android,
      iOS: darwin,
      macOS: darwin,
      linux: linux,
      windows: windows,
    );

    await _notifications.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) {
          _tapController.add(payload);
        }
      },
    );

    try {
      final launch = await _notifications.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        _pendingLaunchPayload = launch?.notificationResponse?.payload;
      }
    } catch (error) {
      dev.log('Launch details unavailable: $error', name: 'NOTIFICATIONS');
    }

    _initialized = true;
    dev.log('Notifications initialized', name: 'NOTIFICATIONS');
  }

  /// Returns the payload that launched the app, once. Used by the navigation
  /// shell to open the right tab after a cold start from a notification.
  String? takeLaunchPayload() {
    final payload = _pendingLaunchPayload;
    _pendingLaunchPayload = null;
    return payload;
  }

  Future<bool?> requestPermissions({bool requestExactAlarms = false}) async {
    if (!_initialized) return null;
    if (kIsWeb) return null;

    if (Platform.isAndroid) {
      final android = _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final notifications = await android?.requestNotificationsPermission();
      if (requestExactAlarms) {
        try {
          _exactAlarmsAllowed =
              await android?.requestExactAlarmsPermission() ?? false;
        } catch (error) {
          _exactAlarmsAllowed = false;
          dev.log('Exact alarms unavailable: $error', name: 'NOTIFICATIONS');
        }
      }
      return notifications;
    }
    if (Platform.isIOS) {
      return _notifications
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    }
    if (Platform.isMacOS) {
      return _notifications
          .resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    }
    return true;
  }

  Future<bool?> areNotificationsEnabled() async {
    if (!_initialized) return null;
    if (kIsWeb) return null;
    if (Platform.isAndroid) {
      return _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.areNotificationsEnabled();
    }
    return true;
  }

  Future<void> scheduleAll(List<ReminderRequest> requests) async {
    if (!_initialized) return;
    if (!kIsWeb && Platform.isLinux) {
      // The Linux backend has no scheduler API. The app still shows in-app
      // state; reminders are simply not programmable there.
      dev.log(
        'Scheduled notifications are not supported on Linux',
        name: 'NOTIFICATIONS',
      );
      return;
    }

    await _cancelWindow(DateTime.now());
    for (final request in requests) {
      try {
        await _notifications.zonedSchedule(
          id: request.id,
          scheduledDate: tz.TZDateTime.from(
            request.scheduledAt.toUtc(),
            tz.UTC,
          ),
          notificationDetails: _details,
          androidScheduleMode: _androidScheduleMode,
          title: request.title,
          body: request.body,
          payload: request.payload,
        );
      } catch (error) {
        dev.log(
          'Could not schedule notification ${request.id}: $error',
          name: 'NOTIFICATIONS',
        );
      }
    }
  }

  Future<void> showTestNotification() async {
    if (!_initialized) return;
    await _notifications.show(
      id: 999999,
      title: 'Rondón',
      body: 'Las notificaciones funcionan en este dispositivo.',
      notificationDetails: _details,
      payload: 'home',
    );
  }

  Future<List<int>> pendingReminderIds() async {
    if (!_initialized) return const [];
    final pending = await _notifications.pendingNotificationRequests();
    return pending.map((request) => request.id).toList();
  }

  Future<void> _cancelWindow(DateTime now) async {
    final today = DateTime(now.year, now.month, now.day);
    for (var offset = 0; offset <= 8; offset++) {
      final day = DateTime(today.year, today.month, today.day + offset);
      await _notifications.cancel(id: reminderId(day, morning: true));
      await _notifications.cancel(id: reminderId(day, morning: false));
    }
  }

  AndroidScheduleMode get _androidScheduleMode => _exactAlarmsAllowed
      ? AndroidScheduleMode.exactAllowWhileIdle
      : AndroidScheduleMode.inexactAllowWhileIdle;

  NotificationDetails get _details => const NotificationDetails(
    android: AndroidNotificationDetails(
      'rondon_alerts',
      'Alertas Rondón',
      channelDescription: 'Recordatorios de guardias y auditorías',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
    linux: LinuxNotificationDetails(),
    windows: WindowsNotificationDetails(),
  );

  Future<void> dispose() async {
    await _tapController.close();
  }
}
