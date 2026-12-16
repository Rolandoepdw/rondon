// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/services/backup_service.dart';
import 'package:rondon/database/app_database.dart';

import '_audit_support.dart';

void main() {
  setUpAll(AuditHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late BackupService backups;

  setUp(() async {
    await AuditHarness.reset();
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
  });

  Future<File> legacyBackup(
    String name,
    List<Map<String, Object?>> exceptions,
  ) async {
    final created = await backups.createBackup();
    final source = created.fold(
      (failure) => throw StateError(failure.message),
      (value) => value,
    );
    final payload =
        jsonDecode(await File(source.path).readAsString())
            as Map<String, dynamic>;
    payload['schemaVersion'] = 8;
    (payload['tables'] as Map<String, dynamic>)['schedule_exceptions'] =
        exceptions;
    final dir = p.dirname(db.path);
    final file = File(p.join(dir, name));
    await file.writeAsString(jsonEncode(payload));
    return file;
  }

  test('PROBE: restoring a v8 backup keeps overlapping exceptions', () async {
    final file = await legacyBackup('legacy-overlap.json', [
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
    ]);

    final restored = await backups.restoreBackup(file.path);
    final rows = await db.query(
      'schedule_exceptions',
      columns: ['id', 'date', 'shift_template_id'],
      orderBy: 'id ASC',
    );
    print(
      'RESTORE-OVERLAP right=${restored.isRight()} '
      'rows=$rows',
    );
  });

  test('PROBE: restoring a v8 backup with duplicate exceptions fails', () async {
    final file = await legacyBackup('legacy-duplicates.json', [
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
    ]);

    final restored = await backups.restoreBackup(file.path);
    final message = restored.fold(
      (failure) => failure.message,
      (_) => 'RIGHT',
    );
    final rows = await db.query('schedule_exceptions');
    print(
      'RESTORE-DUP right=${restored.isRight()} '
      'message=${message.replaceAll('\n', ' ')} rows=${rows.length}',
    );
  });
}
