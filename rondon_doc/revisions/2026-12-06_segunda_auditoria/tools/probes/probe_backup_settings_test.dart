// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/services/backup_service.dart';
import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/core/utils/seed_scenario.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/settings/data/repositories/settings_repository_impl.dart';

import '_audit_support.dart';

void main() {
  setUpAll(AuditHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late BackupService backups;
  late SettingsRepositoryImpl settings;

  setUp(() async {
    await AuditHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    backups = BackupService(appDatabase: appDatabase);
    settings = SettingsRepositoryImpl(appDatabase: appDatabase);
    await DatabaseSeeder.load(SeedScenario.demoFull, anchor: DateTime(2026, 11, 1));
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('PROBE: restoring an older backup leaves notification settings absent', () async {
    final created = await backups.createBackup();
    final info = created.getOrElse(() => throw StateError('x'));
    final payload = jsonDecode(await File(info.path).readAsString()) as Map<String, dynamic>;
    payload['schemaVersion'] = 7;
    final settingsRows = (payload['tables'] as Map<String, dynamic>)['app_settings'] as List;
    settingsRows.removeWhere(
      (row) => row is Map &&
          (row['key'] == 'notifications_enabled' ||
              row['key'] == 'reminder_morning_enabled' ||
              row['key'] == 'reminder_evening_enabled'),
    );
    final modified = File(p.join(p.dirname(info.path), 'older-backup.json'));
    await modified.writeAsString(jsonEncode(payload));

    final restored = await backups.restoreBackup(modified.path);
    print('RESTORE right=${restored.isRight()} left=${restored.fold((f) => f.message, (_) => '')}');

    final rows = await db.query(
      'app_settings',
      where: 'key IN (?, ?, ?)',
      whereArgs: [
        'notifications_enabled',
        'reminder_morning_enabled',
        'reminder_evening_enabled',
      ],
    );
    print('KEYS after restore=${rows.length}');

    final before = await settings.getNotificationsEnabled();
    final write = await settings.setNotificationsEnabled(false);
    final after = await settings.getNotificationsEnabled();
    print(
      'TOGGLE right=${write.isRight()} '
      'before=${before.fold((f) => 'LEFT:${f.message}', (v) => '$v')} '
      'after=${after.fold((f) => 'LEFT:${f.message}', (v) => '$v')}',
    );
  });
}
