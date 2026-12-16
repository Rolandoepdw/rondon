import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/services/database_recovery_service.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';

import '../support/db_harness.dart';

Future<void> _createLegacyV2(
  String path, {
  required List<Map<String, Object?>> shifts,
  required List<Map<String, Object?>> assignments,
  List<Map<String, Object?>> ledger = const [],
  Map<String, int> balances = const {},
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
            'balance': balances[neighborId] ?? 0,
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
            'is_substitute': 1,
            'substitute_for_neighbor_id': 'n2',
            'attendance_status': 'PRESENTE',
            'effective_operational_profile': 'SUPPORT',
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
        balances: const {'n1': 1},
      );

      final appDatabase = AppDatabase.instance;
      final db = await appDatabase.database;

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
      expect(kept['is_substitute'], 1);
      expect(kept['substitute_for_neighbor_id'], 'n2');
      expect(kept['effective_operational_profile'], 'SUPPORT');

      final ledger = await db.query('balance_ledger_records');
      expect(ledger.single['scheduled_shift_id'], 'keep');

      final repository = ShiftRepositoryImpl(
        appDatabase: appDatabase,
        now: () => DateTime(2026, 12, 12, 12),
      );
      final reopened = await repository.reopenShiftAudit(
        shiftId: 'keep',
        reason: 'Verificar recompensa del refuerzo',
      );
      expect(reopened.isRight(), true);
      final audited = await repository.auditShiftAttendance(
        shiftId: 'keep',
        attendanceMap: {'n1': AttendanceStatus.presente},
      );
      expect(audited.isRight(), true);

      final netRows = await db.rawQuery(
        '''
        SELECT COALESCE(SUM(delta), 0) AS net
        FROM balance_ledger_records
        WHERE scheduled_shift_id = ? AND neighbor_id = ?
      ''',
        ['keep', 'n1'],
      );
      expect(netRows.single['net'], 1);
      final neighbor = await db.query(
        'neighbors',
        columns: ['balance'],
        where: 'id = ?',
        whereArgs: ['n1'],
      );
      expect(neighbor.single['balance'], 1);
    },
  );

  test('migrated v2 gains ledger triggers and indexes and moves balances on '
      'audit and reopen', () async {
    await _createLegacyV2(
      path,
      shifts: [
        {'id': 's1', 'status': 'PLANIFICADO'},
      ],
      assignments: [
        {
          'id': 'a1',
          'scheduled_shift_id': 's1',
          'neighbor_id': 'n1',
          'attendance_status': 'PENDIENTE',
        },
      ],
      balances: const {'n1': 5},
    );

    final appDatabase = AppDatabase.instance;
    final db = await appDatabase.database;

    final triggers = await db.rawQuery('''
        SELECT name FROM sqlite_master
        WHERE type = 'trigger' AND tbl_name = 'balance_ledger_records'
        ORDER BY name
      ''');
    expect(triggers.map((row) => row['name']).toList(), [
      'trg_ledger_ad',
      'trg_ledger_ai',
      'trg_ledger_au',
    ]);

    final indexes = await db.rawQuery('''
        SELECT name FROM sqlite_master
        WHERE type = 'index' AND tbl_name IN (
          'scheduled_shifts', 'shift_assignments', 'neighbors',
          'balance_ledger_records'
        )
      ''');
    final indexNames = indexes.map((row) => row['name']).toSet();
    expect(
      indexNames,
      containsAll({
        'idx_shifts_date',
        'idx_shifts_date_template',
        'idx_assignments_neighbor',
        'idx_assignments_shift',
        'idx_assignments_neighbor_shift',
        'idx_neighbors_balance',
        'idx_neighbors_active',
        'idx_ledger_neighbor',
        'idx_ledger_shift',
      }),
    );

    final legacyBalance = await db.query(
      'neighbors',
      columns: ['balance'],
      where: 'id = ?',
      whereArgs: ['n1'],
    );
    expect(legacyBalance.single['balance'], 0);

    final repository = ShiftRepositoryImpl(
      appDatabase: appDatabase,
      now: () => DateTime(2026, 12, 12, 12),
    );
    final audited = await repository.auditShiftAttendance(
      shiftId: 's1',
      attendanceMap: {'n1': AttendanceStatus.falta},
    );
    expect(audited.isRight(), true);

    final ledgerAfterAudit = await db.rawQuery(
      '''
        SELECT COALESCE(SUM(delta), 0) AS net
        FROM balance_ledger_records
        WHERE neighbor_id = ?
      ''',
      ['n1'],
    );
    expect(ledgerAfterAudit.single['net'], -1);
    final balanceAfterAudit = await db.query(
      'neighbors',
      columns: ['balance'],
      where: 'id = ?',
      whereArgs: ['n1'],
    );
    expect(balanceAfterAudit.single['balance'], -1);

    final reopened = await repository.reopenShiftAudit(
      shiftId: 's1',
      reason: 'Revisar ausencia',
    );
    expect(reopened.isRight(), true);
    final ledgerAfterReopen = await db.rawQuery(
      '''
        SELECT COALESCE(SUM(delta), 0) AS net
        FROM balance_ledger_records
        WHERE neighbor_id = ?
      ''',
      ['n1'],
    );
    expect(ledgerAfterReopen.single['net'], 0);
    final balanceAfterReopen = await db.query(
      'neighbors',
      columns: ['balance'],
      where: 'id = ?',
      whereArgs: ['n1'],
    );
    expect(balanceAfterReopen.single['balance'], 0);

    await appDatabase.close();
    final reopenedDb = await AppDatabase.instance.database;
    final again = await reopenedDb.rawQuery('''
        SELECT name FROM sqlite_master
        WHERE type = 'trigger' AND tbl_name = 'balance_ledger_records'
        ORDER BY name
      ''');
    expect(again.length, 3);
  });

  test(
    'v2 duplicate PRESENTE ledgers keep a single substitute reward',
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
            'is_substitute': 1,
            'substitute_for_neighbor_id': 'n2',
            'attendance_status': 'PRESENTE',
            'balance_impacted': 1,
          },
          {
            'id': 'a-dup',
            'scheduled_shift_id': 'duplicate',
            'neighbor_id': 'n1',
            'is_substitute': 1,
            'substitute_for_neighbor_id': 'n2',
            'attendance_status': 'PRESENTE',
            'balance_impacted': 1,
          },
        ],
        ledger: [
          {
            'id': 'ledger-1',
            'neighbor_id': 'n1',
            'scheduled_shift_id': 'keep',
            'delta': 1,
            'reason': 'COBERTURA_VOLUNTARIA',
          },
          {
            'id': 'ledger-2',
            'neighbor_id': 'n1',
            'scheduled_shift_id': 'duplicate',
            'delta': 1,
            'reason': 'COBERTURA_VOLUNTARIA',
          },
        ],
        balances: const {'n1': 2},
      );

      final db = await AppDatabase.instance.database;
      final assignments = await db.query('shift_assignments');
      expect(assignments.length, 1);
      expect(assignments.single['scheduled_shift_id'], 'keep');
      expect(assignments.single['attendance_status'], 'PRESENTE');

      final ledger = await db.query('balance_ledger_records');
      expect(ledger.length, 1);
      expect(ledger.single['scheduled_shift_id'], 'keep');
      expect(ledger.single['delta'], 1);
      final net = await db.rawQuery(
        '''
        SELECT COALESCE(SUM(delta), 0) AS net
        FROM balance_ledger_records
        WHERE scheduled_shift_id = ? AND neighbor_id = ?
      ''',
        ['keep', 'n1'],
      );
      expect(net.single['net'], 1);
      final neighbor = await db.query(
        'neighbors',
        columns: ['balance'],
        where: 'id = ?',
        whereArgs: ['n1'],
      );
      expect(neighbor.single['balance'], 1);
    },
  );

  test('v2 duplicate FALTA ledgers keep a single absence penalty', () async {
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
          'attendance_status': 'FALTA',
          'balance_impacted': 1,
        },
        {
          'id': 'a-dup',
          'scheduled_shift_id': 'duplicate',
          'neighbor_id': 'n1',
          'attendance_status': 'FALTA',
          'balance_impacted': 1,
        },
      ],
      ledger: [
        {
          'id': 'ledger-1',
          'neighbor_id': 'n1',
          'scheduled_shift_id': 'keep',
          'delta': -1,
          'reason': 'INASISTENCIA',
        },
        {
          'id': 'ledger-2',
          'neighbor_id': 'n1',
          'scheduled_shift_id': 'duplicate',
          'delta': -1,
          'reason': 'INASISTENCIA',
        },
      ],
      balances: const {'n1': -2},
    );

    final db = await AppDatabase.instance.database;
    final assignments = await db.query('shift_assignments');
    expect(assignments.length, 1);
    final ledger = await db.query('balance_ledger_records');
    expect(ledger.length, 1);
    expect(ledger.single['scheduled_shift_id'], 'keep');
    expect(ledger.single['delta'], -1);
    final net = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(delta), 0) AS net
      FROM balance_ledger_records
      WHERE scheduled_shift_id = ? AND neighbor_id = ?
    ''',
      ['keep', 'n1'],
    );
    expect(net.single['net'], -1);
    final neighbor = await db.query(
      'neighbors',
      columns: ['balance'],
      where: 'id = ?',
      whereArgs: ['n1'],
    );
    expect(neighbor.single['balance'], -1);
  });

  test('v2 consolidation keeps legitimate correction pairs net-zero', () async {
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
          'is_substitute': 1,
          'substitute_for_neighbor_id': 'n2',
          'attendance_status': 'PRESENTE',
          'balance_impacted': 1,
        },
        {
          'id': 'a-dup',
          'scheduled_shift_id': 'duplicate',
          'neighbor_id': 'n1',
          'is_substitute': 1,
          'substitute_for_neighbor_id': 'n2',
          'attendance_status': 'PRESENTE',
          'balance_impacted': 1,
        },
      ],
      ledger: [
        {
          'id': 'ledger-1',
          'neighbor_id': 'n1',
          'scheduled_shift_id': 'keep',
          'delta': 1,
          'reason': 'COBERTURA_VOLUNTARIA',
        },
        {
          'id': 'ledger-2',
          'neighbor_id': 'n1',
          'scheduled_shift_id': 'duplicate',
          'delta': 1,
          'reason': 'COBERTURA_VOLUNTARIA',
        },
        {
          'id': 'ledger-3',
          'neighbor_id': 'n1',
          'scheduled_shift_id': 'duplicate',
          'delta': -1,
          'reason': 'AJUSTE_MANUAL_ADMIN',
        },
      ],
      balances: const {'n1': 1},
    );

    final db = await AppDatabase.instance.database;
    final ledger = await db.query('balance_ledger_records');
    expect(ledger.length, 3);
    expect(ledger.every((row) => row['scheduled_shift_id'] == 'keep'), true);
    final net = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(delta), 0) AS net
      FROM balance_ledger_records
      WHERE scheduled_shift_id = ? AND neighbor_id = ?
    ''',
      ['keep', 'n1'],
    );
    expect(net.single['net'], 1);
    final neighbor = await db.query(
      'neighbors',
      columns: ['balance'],
      where: 'id = ?',
      whereArgs: ['n1'],
    );
    expect(neighbor.single['balance'], 1);
  });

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
        throwsA(
          isA<MigrationConflictException>().having(
            (error) => error.message,
            'message',
            allOf(
              contains('No se puede actualizar la base de datos'),
              isNot(contains('Bad state')),
            ),
          ),
        ),
      );

      final raw = await databaseFactory.openDatabase(path);
      final shifts = await raw.query('scheduled_shifts', orderBy: 'id ASC');
      expect(shifts.map((row) => row['id']), ['duplicate', 'keep']);
      final version = await raw.getVersion();
      expect(version, 2);
      await raw.close();

      final recovery = await DatabaseRecoveryService().preserveRawCopy(
        sourcePath: path,
        now: () => DateTime(2026, 12, 16, 10),
      );
      expect(await File(recovery).exists(), true);
      final recovered = await databaseFactory.openDatabase(recovery);
      final recoveredShifts = await recovered.query('scheduled_shifts');
      expect(recoveredShifts.length, 2);
      expect(await recovered.getVersion(), 2);
      await recovered.close();
    },
  );
}
