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
    directory = await Directory.systemTemp.createTemp('rondon_v8_');
    path = join(directory.path, 'rondon.db');
    AppDatabase.databasePathOverride = path;

    final legacy = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 8,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL, description TEXT)',
          );
          await db.execute(
            'CREATE TABLE shift_templates (id TEXT PRIMARY KEY, name TEXT, start_time TEXT, end_time TEXT, allowed_gender TEXT, target_quota INTEGER, min_active_profiles INTEGER, display_order INTEGER, is_active INTEGER)',
          );
          await db.execute(
            'CREATE TABLE base_squads (id TEXT PRIMARY KEY, name TEXT, shift_template_id TEXT, created_at TEXT)',
          );
          await db.execute(
            'CREATE TABLE neighbors (id TEXT PRIMARY KEY, full_name TEXT, phone TEXT, gender TEXT, operational_profile TEXT, base_squad_id TEXT, balance INTEGER DEFAULT 0, is_active INTEGER DEFAULT 1, notes TEXT, created_at TEXT)',
          );
          await db.execute('''
            CREATE TABLE scheduled_shifts (
              id TEXT PRIMARY KEY,
              date TEXT NOT NULL,
              shift_template_id TEXT NOT NULL,
              status TEXT NOT NULL,
              notes TEXT,
              created_at TEXT,
              template_name TEXT,
              start_time TEXT,
              end_time TEXT,
              target_quota INTEGER,
              min_active_profiles INTEGER,
              allowed_gender TEXT
            )
          ''');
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
          await db.execute('''
            CREATE TABLE schedule_change_log (
              id TEXT PRIMARY KEY,
              action TEXT NOT NULL,
              shift_id TEXT,
              neighbor_id TEXT,
              target_shift_id TEXT,
              target_neighbor_id TEXT,
              reason TEXT,
              violations TEXT,
              created_at TEXT NOT NULL DEFAULT (datetime('now')),
              shift_date TEXT,
              shift_template_id TEXT,
              shift_template_name TEXT,
              target_shift_date TEXT,
              target_shift_template_id TEXT,
              target_shift_template_name TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE schedule_exceptions (
              id TEXT PRIMARY KEY,
              date TEXT NOT NULL,
              shift_template_id TEXT,
              reason TEXT,
              created_at TEXT NOT NULL DEFAULT (datetime('now'))
            )
          ''');

          await db.insert('shift_templates', {
            'id': 'tpl-1',
            'name': 'Turno',
            'start_time': '20:00',
            'end_time': '00:00',
            'allowed_gender': 'MIXED',
            'target_quota': 2,
            'min_active_profiles': 1,
            'display_order': 1,
            'is_active': 1,
          });
          await db.insert('scheduled_shifts', {
            'id': 's1',
            'date': '2026-11-20',
            'shift_template_id': 'tpl-1',
            'status': 'PLANIFICADO',
          });
          await db.insert('schedule_change_log', {
            'id': 'log-1',
            'action': 'ADD',
            'shift_id': 's1',
            'neighbor_id': 'n1',
            'created_at': '2026-11-01 10:00:00',
          });
          await db.insert('schedule_exceptions', {
            'id': 'global',
            'date': '2027-01-10',
            'shift_template_id': null,
            'reason': 'Global legacy',
          });
          await db.insert('schedule_exceptions', {
            'id': 'specific',
            'date': '2027-01-10',
            'shift_template_id': 'tpl-1',
            'reason': 'Specific legacy',
          });
          await db.insert('schedule_exceptions', {
            'id': 'dup-a',
            'date': '2027-01-11',
            'shift_template_id': 'tpl-1',
            'reason': 'Duplicate specific A',
          });
          await db.insert('schedule_exceptions', {
            'id': 'dup-b',
            'date': '2027-01-11',
            'shift_template_id': 'tpl-1',
            'reason': 'Duplicate specific B',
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
    'v8 overlapping exceptions are deduplicated when migrating to v9',
    () async {
      final db = await AppDatabase.instance.database;

      final exceptions = await db.query(
        'schedule_exceptions',
        columns: ['id', 'date', 'shift_template_id'],
        orderBy: 'date ASC, id ASC',
      );
      expect(exceptions.length, 2);
      expect(exceptions[0]['id'], 'global');
      expect(exceptions[0]['shift_template_id'], isNull);
      expect(exceptions[1]['id'], 'dup-a');
      expect(exceptions[1]['date'], '2027-01-11');

      final overlap = await db.rawQuery('''
      SELECT date
      FROM schedule_exceptions
      GROUP BY date
      HAVING SUM(CASE WHEN shift_template_id IS NULL THEN 1 ELSE 0 END) > 0
         AND SUM(CASE WHEN shift_template_id IS NOT NULL THEN 1 ELSE 0 END) > 0
    ''');
      expect(overlap, isEmpty);

      final indexes = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' "
        "AND name = 'idx_exceptions_unique'",
      );
      expect(indexes, isNotEmpty);
      expect(await db.getVersion(), 9);

      final shift = (await db.query('scheduled_shifts')).single;
      expect(shift['display_order'], 1);
      final log = (await db.query('schedule_change_log')).single;
      expect(log['shift_snapshot_id'], 's1');
    },
  );
}
