// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';

import '_audit_support.dart';

Future<void> _createLegacyV2(String path) async {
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
          'full_name': 'N1',
          'gender': 'MALE',
          'operational_profile': 'ACTIVE',
          'balance': 0,
          'is_active': 1,
        });
        await db.insert('scheduled_shifts', {
          'id': 's1',
          'date': '2026-11-20',
          'shift_template_id': 'tpl-1',
          'status': 'PLANIFICADO',
        });
        await db.insert('shift_assignments', {
          'id': 'a1',
          'scheduled_shift_id': 's1',
          'neighbor_id': 'n1',
          'attendance_status': 'PENDIENTE',
          'effective_operational_profile': 'ACTIVE',
          'balance_impacted': 0,
        });
      },
    ),
  );
  await legacy.close();
}

Future<void> _snapshot(String label, Database db) async {
  final triggers = await db.rawQuery('''
    SELECT name FROM sqlite_master
    WHERE type = 'trigger' AND tbl_name = 'balance_ledger_records'
    ORDER BY name
  ''');
  final indexes = await db.rawQuery('''
    SELECT name FROM sqlite_master
    WHERE type = 'index' AND tbl_name IN (
      'scheduled_shifts', 'shift_assignments', 'neighbors', 'balance_ledger_records'
    )
    ORDER BY name
  ''');
  final ledger = await db.rawQuery(
    'SELECT COALESCE(SUM(delta), 0) AS net, COUNT(*) AS rows '
    'FROM balance_ledger_records',
  );
  final balance = await db.query(
    'neighbors',
    columns: ['balance'],
    where: 'id = ?',
    whereArgs: ['n1'],
  );
  print(
    '$label triggers=${triggers.map((r) => r['name']).toList()} '
    'indexes=${indexes.map((r) => r['name']).toList()}',
  );
  print(
    '$label ledgerRows=${ledger.single['rows']} net=${ledger.single['net']} '
    'balance=${balance.single['balance']}',
  );
}

void main() {
  setUpAll(AuditHarness.initFfi);

  test('PROBE: v2->v9 upgrade omits ledger insert/delete triggers', () async {
    await AuditHarness.reset();
    await _createLegacyV2(AppDatabase.databasePathOverride!);

    final appDatabase = AppDatabase.instance;
    final db = await appDatabase.database;
    final repository = ShiftRepositoryImpl(
      appDatabase: appDatabase,
      now: () => DateTime(2026, 12, 12, 12),
    );

    await _snapshot('LEGACY-BEFORE', db);
    final audited = await repository.auditShiftAttendance(
      shiftId: 's1',
      attendanceMap: {'n1': AttendanceStatus.falta},
    );
    print('LEGACY auditRight=${audited.isRight()}');
    await _snapshot('LEGACY-AFTER', db);

    await appDatabase.close();
    AppDatabase.databasePathOverride = null;
  });

  test('PROBE: fresh v9 database has all ledger triggers (control)', () async {
    await AuditHarness.reset();
    final appDatabase = AppDatabase.instance;
    final db = await appDatabase.database;
    await insertTemplate(db, 'tpl-1', quota: 2);
    await insertNeighbor(db, 'n1', name: 'N1');
    await insertShift(db, 's1', '2026-11-20', 'tpl-1');
    await insertAssignment(db, 'a1', 's1', 'n1');
    final repository = ShiftRepositoryImpl(
      appDatabase: appDatabase,
      now: () => DateTime(2026, 12, 12, 12),
    );

    await _snapshot('FRESH-BEFORE', db);
    final audited = await repository.auditShiftAttendance(
      shiftId: 's1',
      attendanceMap: {'n1': AttendanceStatus.falta},
    );
    print('FRESH auditRight=${audited.isRight()}');
    await _snapshot('FRESH-AFTER', db);

    await appDatabase.close();
    AppDatabase.databasePathOverride = null;
  });
}
