import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';

import '../support/db_harness.dart';

void main() {
  setUpAll(DbHarness.initFfi);

  late Directory directory;
  late String path;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('rondon_v5_');
    path = join(directory.path, 'rondon.db');
    AppDatabase.databasePathOverride = path;

    final legacy = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 5,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL, description TEXT)',
          );
          await db.execute(
            'CREATE TABLE shift_templates (id TEXT PRIMARY KEY, name TEXT, start_time TEXT, end_time TEXT, allowed_gender TEXT, target_quota INTEGER, min_active_profiles INTEGER, display_order INTEGER, is_active INTEGER)',
          );
          await db.execute('''
            CREATE TABLE neighbors (
              id TEXT PRIMARY KEY,
              full_name TEXT,
              phone TEXT,
              gender TEXT,
              operational_profile TEXT,
              base_squad_id TEXT,
              balance INTEGER DEFAULT 0,
              is_active INTEGER DEFAULT 1,
              notes TEXT,
              created_at TEXT
            )
          ''');
          await db.execute(
            'CREATE TABLE scheduled_shifts (id TEXT PRIMARY KEY, date TEXT NOT NULL, shift_template_id TEXT NOT NULL, status TEXT NOT NULL, notes TEXT, created_at TEXT)',
          );
          await db.execute('''
            CREATE TABLE shift_assignments (
              id TEXT PRIMARY KEY,
              scheduled_shift_id TEXT,
              neighbor_id TEXT,
              is_substitute INTEGER DEFAULT 0,
              substitute_for_neighbor_id TEXT,
              attendance_status TEXT DEFAULT 'PENDIENTE',
              effective_operational_profile TEXT DEFAULT 'ACTIVE',
              balance_impacted INTEGER DEFAULT 0,
              created_at TEXT,
              UNIQUE(scheduled_shift_id, neighbor_id)
            )
          ''');
          await db.execute('''
            CREATE TABLE balance_ledger_records (
              id TEXT PRIMARY KEY,
              neighbor_id TEXT,
              scheduled_shift_id TEXT,
              delta INTEGER,
              reason TEXT,
              notes TEXT,
              created_at TEXT
            )
          ''');
          await db.execute(
            'CREATE TABLE schedule_change_log (id TEXT PRIMARY KEY, action TEXT NOT NULL, shift_id TEXT NOT NULL, neighbor_id TEXT NOT NULL, target_shift_id TEXT, target_neighbor_id TEXT, reason TEXT, violations TEXT, created_at TEXT NOT NULL DEFAULT (datetime(\'now\')))',
          );
          await db.insert('app_settings', {
            'key': 'min_days_between_shifts',
            'value': '0',
          });
          await db.insert('shift_templates', {
            'id': 'tpl-1',
            'name': 'Turno antiguo',
            'start_time': '20:00',
            'end_time': '00:00',
            'allowed_gender': 'MIXED',
            'target_quota': 2,
            'min_active_profiles': 1,
            'display_order': 1,
            'is_active': 1,
          });
          await db.insert('neighbors', {
            'id': 'n1',
            'full_name': 'Vecino antiguo',
          });
          await db.insert('scheduled_shifts', {
            'id': 's1',
            'date': '2026-11-10',
            'shift_template_id': 'tpl-1',
            'status': 'PLANIFICADO',
          });
          await db.insert('schedule_change_log', {
            'id': 'log-1',
            'action': 'ADD',
            'shift_id': 's1',
            'neighbor_id': 'n1',
            'reason': 'Motivo previo',
            'created_at': '2026-11-01 10:00:00',
          });
        },
      ),
    );
    await legacy.close();
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    AppDatabase.databasePathOverride = null;
    if (directory.existsSync()) {
      await directory.delete(recursive: true);
    }
  });

  test(
    'v5 data migrates to v6 snapshots, exceptions and normalized rest',
    () async {
      final db = await AppDatabase.instance.database;

      final shift = (await db.query(
        'scheduled_shifts',
        where: 'id = ?',
        whereArgs: ['s1'],
      )).single;
      expect(shift['template_name'], 'Turno antiguo');
      expect(shift['start_time'], '20:00');
      expect(shift['target_quota'], 2);
      expect(shift['min_active_profiles'], 1);
      expect(shift['allowed_gender'], 'MIXED');

      final log = (await db.query('schedule_change_log')).single;
      expect(log['id'], 'log-1');
      expect(log['reason'], 'Motivo previo');
      expect(log['shift_date'], '2026-11-10');
      expect(log['shift_template_name'], 'Turno antiguo');

      await db.insert('schedule_change_log', {
        'id': 'log-delete',
        'action': 'DELETE_SHIFT',
        'shift_id': null,
        'reason': 'Eliminación manual',
        'shift_date': '2026-11-10',
        'shift_template_name': 'Turno antiguo',
      });
      final deletedLog = await db.query(
        'schedule_change_log',
        where: 'id = ?',
        whereArgs: ['log-delete'],
      );
      expect(deletedLog.single['shift_id'], isNull);

      final exceptions = await db.query('schedule_exceptions');
      expect(exceptions, isEmpty);

      final settings = (await db.query(
        'app_settings',
        where: 'key = ?',
        whereArgs: ['min_days_between_shifts'],
      )).single;
      expect(settings['value'], '1');

      final notificationSettings = await db.query(
        'app_settings',
        where: 'key IN (?, ?, ?)',
        whereArgs: [
          'notifications_enabled',
          'reminder_morning_enabled',
          'reminder_evening_enabled',
        ],
      );
      expect(notificationSettings.length, 3);
      expect(notificationSettings.every((row) => row['value'] == '1'), true);
    },
  );
}
