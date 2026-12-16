import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';

import '../support/db_harness.dart';

Future<void> _createLegacyV2(
  String path, {
  required List<Map<String, Object?>> shifts,
  required List<Map<String, Object?>> assignments,
  List<Map<String, Object?>> ledger = const [],
}) async {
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
        for (final neighborId in ['n1', 'n2', 'n3']) {
          await db.insert('neighbors', {
            'id': neighborId,
            'full_name': 'Vecino $neighborId',
            'gender': 'MALE',
            'operational_profile': 'ACTIVE',
            'is_active': 1,
          });
        }
        for (final shift in shifts) {
          await db.insert('scheduled_shifts', {
            'date': '2026-11-20',
            'shift_template_id': 'tpl-1',
            ...shift,
          });
        }
        for (final assignment in assignments) {
          await db.insert('shift_assignments', {
            'attendance_status': 'PENDIENTE',
            'effective_operational_profile': 'ACTIVE',
            'balance_impacted': 0,
            ...assignment,
          });
        }
        for (final row in ledger) {
          await db.insert('balance_ledger_records', row);
        }
      },
    ),
  );
  await legacy.close();
}

Future<List<Map<String, Object?>>> _auditedWithPending(Database db) {
  return db.rawQuery('''
    SELECT s.id, s.date, a.neighbor_id, a.attendance_status
    FROM scheduled_shifts s
    JOIN shift_assignments a ON a.scheduled_shift_id = s.id
    WHERE s.status = 'AUDITADO' AND a.attendance_status = 'PENDIENTE'
  ''');
}

void main() {
  setUpAll(DbHarness.initFfi);

  late Directory directory;
  late String path;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('rondon_v2_');
    path = join(directory.path, 'rondon.db');
    AppDatabase.databasePathOverride = path;
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    AppDatabase.databasePathOverride = null;
    if (directory.existsSync()) {
      await directory.delete(recursive: true);
    }
  });

  test('v2 duplicate shifts consolidate assignments and ledger without leaving '
      'an audited/pending shift', () async {
    await _createLegacyV2(
      path,
      shifts: [
        {'id': 'keep', 'status': 'PLANIFICADO'},
        {'id': 'duplicate', 'status': 'AUDITADO'},
      ],
      assignments: [
        {'id': 'a1', 'scheduled_shift_id': 'keep', 'neighbor_id': 'n1'},
        {
          'id': 'a2',
          'scheduled_shift_id': 'duplicate',
          'neighbor_id': 'n2',
          'attendance_status': 'PRESENTE',
        },
      ],
      ledger: [
        {
          'id': 'ledger-1',
          'neighbor_id': 'n2',
          'scheduled_shift_id': 'duplicate',
          'delta': 1,
          'reason': 'COBERTURA_VOLUNTARIA',
        },
      ],
    );

    final db = await AppDatabase.instance.database;

    final shifts = await db.query('scheduled_shifts');
    expect(shifts.length, 1);
    expect(shifts.single['id'], 'keep');
    expect(shifts.single['status'], 'REPLANIFICADO');
    expect(await _auditedWithPending(db), isEmpty);

    final assignments = await db.query(
      'shift_assignments',
      orderBy: 'neighbor_id ASC',
    );
    expect(assignments.length, 2);
    expect(
      assignments.every((row) => row['scheduled_shift_id'] == 'keep'),
      true,
    );
    final n1 = assignments.firstWhere((row) => row['neighbor_id'] == 'n1');
    expect(n1['attendance_status'], 'PENDIENTE');
    expect(n1['balance_impacted'], 0);
    final n2 = assignments.firstWhere((row) => row['neighbor_id'] == 'n2');
    expect(n2['attendance_status'], 'PRESENTE');
    expect(n2['balance_impacted'], 1);

    final ledger = await db.query('balance_ledger_records');
    expect(ledger.single['scheduled_shift_id'], 'keep');
  });

  test(
    'v2 duplicate consolidation preserves the decision of the same neighbor',
    () async {
      await _createLegacyV2(
        path,
        shifts: [
          {'id': 'keep', 'status': 'PLANIFICADO'},
          {'id': 'duplicate', 'status': 'AUDITADO'},
        ],
        assignments: [
          {
            'id': 'a-keep',
            'scheduled_shift_id': 'keep',
            'neighbor_id': 'n1',
            'attendance_status': 'PENDIENTE',
          },
          {
            'id': 'a-duplicate',
            'scheduled_shift_id': 'duplicate',
            'neighbor_id': 'n1',
            'attendance_status': 'PRESENTE',
            'balance_impacted': 1,
          },
        ],
        ledger: [
          {
            'id': 'ledger-1',
            'neighbor_id': 'n1',
            'scheduled_shift_id': 'duplicate',
            'delta': 1,
            'reason': 'COBERTURA_VOLUNTARIA',
          },
        ],
      );

      final db = await AppDatabase.instance.database;

      final shifts = await db.query('scheduled_shifts');
      expect(shifts.single['status'], 'AUDITADO');
      expect(await _auditedWithPending(db), isEmpty);

      final assignments = await db.query('shift_assignments');
      expect(assignments.length, 1);
      final kept = assignments.single;
      expect(kept['scheduled_shift_id'], 'keep');
      expect(kept['neighbor_id'], 'n1');
      expect(kept['attendance_status'], 'PRESENTE');
      expect(kept['balance_impacted'], 1);

      final ledger = await db.query('balance_ledger_records');
      expect(ledger.single['scheduled_shift_id'], 'keep');
    },
  );

  test(
    'v2 consolidation merges more than two duplicates and keeps history',
    () async {
      await _createLegacyV2(
        path,
        shifts: [
          {'id': 'keep', 'status': 'PLANIFICADO'},
          {'id': 'dup-1', 'status': 'PLANIFICADO'},
          {'id': 'dup-2', 'status': 'AUDITADO'},
        ],
        assignments: [
          {'id': 'a1', 'scheduled_shift_id': 'keep', 'neighbor_id': 'n1'},
          {'id': 'a2', 'scheduled_shift_id': 'dup-1', 'neighbor_id': 'n2'},
          {
            'id': 'a3',
            'scheduled_shift_id': 'dup-2',
            'neighbor_id': 'n3',
            'attendance_status': 'PRESENTE',
          },
        ],
        ledger: [
          {
            'id': 'ledger-1',
            'neighbor_id': 'n3',
            'scheduled_shift_id': 'dup-2',
            'delta': 1,
            'reason': 'COBERTURA_VOLUNTARIA',
          },
        ],
      );

      final db = await AppDatabase.instance.database;

      final shifts = await db.query('scheduled_shifts');
      expect(shifts.length, 1);
      expect(shifts.single['id'], 'keep');
      expect(shifts.single['status'], 'REPLANIFICADO');
      expect(await _auditedWithPending(db), isEmpty);

      final assignments = await db.query('shift_assignments');
      expect(assignments.length, 3);
      expect(
        assignments.every((row) => row['scheduled_shift_id'] == 'keep'),
        true,
      );
      final n3 = assignments.firstWhere((row) => row['neighbor_id'] == 'n3');
      expect(n3['attendance_status'], 'PRESENTE');
      expect(n3['balance_impacted'], 1);

      final ledger = await db.query('balance_ledger_records');
      expect(ledger.single['scheduled_shift_id'], 'keep');
    },
  );

  test(
    'v2 consolidation aborts and rolls back when decisions conflict',
    () async {
      await _createLegacyV2(
        path,
        shifts: [
          {'id': 'keep', 'status': 'AUDITADO'},
          {'id': 'duplicate', 'status': 'AUDITADO'},
        ],
        assignments: [
          {
            'id': 'a-keep',
            'scheduled_shift_id': 'keep',
            'neighbor_id': 'n1',
            'attendance_status': 'PRESENTE',
            'balance_impacted': 1,
          },
          {
            'id': 'a-duplicate',
            'scheduled_shift_id': 'duplicate',
            'neighbor_id': 'n1',
            'attendance_status': 'FALTA',
            'balance_impacted': 1,
          },
        ],
      );

      await expectLater(
        AppDatabase.instance.database,
        throwsA(isA<StateError>()),
      );

      final raw = await databaseFactory.openDatabase(path);
      final shifts = await raw.query('scheduled_shifts', orderBy: 'id ASC');
      expect(shifts.map((row) => row['id']), ['duplicate', 'keep']);
      final version = await raw.getVersion();
      expect(version, 2);
      await raw.close();
    },
  );
}
