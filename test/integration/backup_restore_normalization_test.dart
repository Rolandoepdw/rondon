import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/services/backup_service.dart';
import 'package:rondon/database/app_database.dart';

import '../support/db_harness.dart';
import '../support/shift_fixtures.dart';

void main() {
  setUpAll(DbHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late BackupService backups;

  setUp(() async {
    await DbHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    backups = BackupService(
      appDatabase: appDatabase,
      now: () => DateTime(2026, 12, 16, 10),
    );
    await insertTemplate(db, 'tpl-1');
    await insertNeighbor(db, 'n1', name: 'N1');
  });

  tearDown(() async {
    await appDatabase.close();
    await DbHarness.cleanup();
  });

  Future<String> legacyV8Backup(
    String name,
    List<Map<String, Object?>> exceptions,
  ) async {
    final created = await backups.createBackup();
    final source = created.getOrElse(
      () => throw StateError('No se pudo crear la copia'),
    );
    final payload = jsonDecode(
      await File(source.path).readAsString(),
    ) as Map<String, dynamic>;
    payload['schemaVersion'] = 8;
    (payload['tables'] as Map<String, dynamic>)['schedule_exceptions'] =
        exceptions;
    final file = File(p.join(p.dirname(db.path), name));
    await file.writeAsString(jsonEncode(payload));
    return file.path;
  }

  test('restoring a v8 backup deduplicates exact legacy exceptions', () async {
    final path = await legacyV8Backup('legacy-v8-duplicates.json', [
      {
        'id': 'dup-a',
        'date': '2027-01-10',
        'shift_template_id': 'tpl-1',
        'reason': 'Duplicate legacy A',
        'created_at': '2026-01-01 00:00:00',
      },
      {
        'id': 'dup-b',
        'date': '2027-01-10',
        'shift_template_id': 'tpl-1',
        'reason': 'Duplicate legacy B',
        'created_at': '2026-01-01 00:00:00',
      },
      {
        'id': 'other-date',
        'date': '2027-01-11',
        'shift_template_id': 'tpl-1',
        'reason': 'Other date',
        'created_at': '2026-01-01 00:00:00',
      },
    ]);

    final restored = await backups.restoreBackup(path);
    expect(restored.isRight(), true);

    final rows = await db.query(
      'schedule_exceptions',
      columns: ['id', 'date'],
      orderBy: 'date ASC',
    );
    expect(rows.length, 2);
    expect(rows[0]['id'], 'dup-a');
    expect(rows[0]['date'], '2027-01-10');
    expect(rows[1]['id'], 'other-date');

    final duplicates = await db.rawQuery('''
      SELECT date, shift_template_id, COUNT(*) AS total
      FROM schedule_exceptions
      GROUP BY date, COALESCE(shift_template_id, '*')
      HAVING COUNT(*) > 1
    ''');
    expect(duplicates, isEmpty);
  });

  test('restoring a v8 backup keeps the global exception over overlapping '
      'template-specific rows', () async {
    final path = await legacyV8Backup('legacy-v8-overlap.json', [
      {
        'id': 'global',
        'date': '2027-01-10',
        'shift_template_id': null,
        'reason': 'Global legacy',
        'created_at': '2026-01-01 00:00:00',
      },
      {
        'id': 'specific',
        'date': '2027-01-10',
        'shift_template_id': 'tpl-1',
        'reason': 'Specific legacy',
        'created_at': '2026-01-01 00:00:00',
      },
      {
        'id': 'specific-other-date',
        'date': '2027-01-12',
        'shift_template_id': 'tpl-1',
        'reason': 'Other date specific',
        'created_at': '2026-01-01 00:00:00',
      },
    ]);

    final restored = await backups.restoreBackup(path);
    expect(restored.isRight(), true);

    final rows = await db.query(
      'schedule_exceptions',
      columns: ['id', 'date', 'shift_template_id'],
      orderBy: 'date ASC',
    );
    expect(rows.length, 2);
    expect(rows[0]['id'], 'global');
    expect(rows[0]['shift_template_id'], isNull);
    expect(rows[1]['id'], 'specific-other-date');

    final overlap = await db.rawQuery('''
        SELECT date
        FROM schedule_exceptions
        GROUP BY date
        HAVING SUM(CASE WHEN shift_template_id IS NULL THEN 1 ELSE 0 END) > 0
           AND SUM(CASE WHEN shift_template_id IS NOT NULL THEN 1 ELSE 0 END) > 0
      ''');
    expect(overlap, isEmpty);
  });
}
