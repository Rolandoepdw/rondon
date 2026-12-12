// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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
    backups = BackupService(appDatabase: appDatabase);
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'Original');
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('PROBE: safety backup can overwrite the backup being restored', () async {
    final created = await backups.createBackup();
    final path = created.getOrElse(() => throw StateError('x')).path;
    final before = await File(path).readAsString();
    final beforePayload = jsonDecode(before) as Map<String, dynamic>;
    final beforeName =
        (((beforePayload['tables'] as Map)['neighbors'] as List).single
            as Map)['full_name'];
    final dbVersion = await (await appDatabase.database).getVersion();
    print(
      'COLLISION before=$path name=$beforeName '
      'dbVersion=$dbVersion payloadSchema=${beforePayload['schemaVersion']}',
    );

    await db.update(
      'neighbors',
      {'full_name': 'Cambiado antes de restaurar'},
      where: 'id = ?',
      whereArgs: ['n1'],
    );

    final restored = await backups.restoreBackup(path);
    print('COLLISION restoreRight=${restored.isRight()}');

    final files = await backups.listBackups();
    final after = await File(path).readAsString();
    final afterPayload = jsonDecode(after) as Map<String, dynamic>;
    final afterName =
        (((afterPayload['tables'] as Map)['neighbors'] as List).single
            as Map)['full_name'];
    print(
      'COLLISION files=${files.fold((f) => 'LEFT', (v) => v.length)} '
      'pathExists=${await File(path).exists()} afterName=$afterName',
    );
  });
}
