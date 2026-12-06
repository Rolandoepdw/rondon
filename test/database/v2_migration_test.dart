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
    directory = await Directory.systemTemp.createTemp('rondon_v2_');
    path = join(directory.path, 'rondon.db');
    AppDatabase.databasePathOverride = path;

    final legacy = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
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
          await db.execute(
            'CREATE TABLE scheduled_shifts (id TEXT PRIMARY KEY, date TEXT, shift_template_id TEXT, status TEXT, notes TEXT, created_at TEXT)',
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

          await db.insert('app_settings', {
            'key': 'min_days_between_shifts',
            'value': '3',
          });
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
          await db.insert('neighbors', {
            'id': 'n1',
            'full_name': 'One',
            'gender': 'MALE',
            'operational_profile': 'ACTIVE',
            'is_active': 1,
          });
          await db.insert('neighbors', {
            'id': 'n2',
            'full_name': 'Two',
            'gender': 'MALE',
            'operational_profile': 'ACTIVE',
            'is_active': 1,
          });
          await db.insert('scheduled_shifts', {
            'id': 'keep',
            'date': '2026-11-20',
            'shift_template_id': 'tpl-1',
            'status': 'PLANIFICADO',
          });
          await db.insert('scheduled_shifts', {
            'id': 'duplicate',
            'date': '2026-11-20',
            'shift_template_id': 'tpl-1',
            'status': 'AUDITADO',
          });
          await db.insert('shift_assignments', {
            'id': 'a1',
            'scheduled_shift_id': 'keep',
            'neighbor_id': 'n1',
            'attendance_status': 'PENDIENTE',
            'effective_operational_profile': 'ACTIVE',
          });
          await db.insert('shift_assignments', {
            'id': 'a2',
            'scheduled_shift_id': 'duplicate',
            'neighbor_id': 'n2',
            'attendance_status': 'PRESENTE',
            'effective_operational_profile': 'ACTIVE',
          });
          await db.insert('balance_ledger_records', {
            'id': 'ledger-1',
            'neighbor_id': 'n2',
            'scheduled_shift_id': 'duplicate',
            'delta': 1,
            'reason': 'COBERTURA_VOLUNTARIA',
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

  test('v2 duplicate shifts consolidate assignments and ledger instead of '
      'deleting them', () async {
    final db = await AppDatabase.instance.database;

    final shifts = await db.query('scheduled_shifts');
    expect(shifts.length, 1);
    expect(shifts.single['id'], 'keep');
    expect(shifts.single['status'], 'AUDITADO');

    final assignments = await db.query(
      'shift_assignments',
      orderBy: 'neighbor_id ASC',
    );
    expect(assignments.length, 2);
    expect(
      assignments.every((row) => row['scheduled_shift_id'] == 'keep'),
      true,
    );

    final ledger = await db.query('balance_ledger_records');
    expect(ledger.single['scheduled_shift_id'], 'keep');
  });
}
