import 'dart:io';

import 'package:flutter/material.dart';

import 'package:rondon/core/services/notification_service.dart';
import 'package:rondon/features/notifications/domain/reminder_schedule.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final service = NotificationService();
  await service.init();
  final target = DateTime.now().add(const Duration(minutes: 2));
  await service.scheduleAll([
    ReminderRequest(
      id: reminderId(target, morning: false),
      scheduledAt: target,
      title: 'Rondón · prueba',
      body: 'Notificación programada desde la app.',
      payload: 'home',
    ),
  ]);
  final pending = await service.pendingReminderIds();
  stdout.writeln('PENDING=${pending.length}:${pending.join(',')}');
  await Future<void>.delayed(const Duration(seconds: 2));
  exit(0);
}
