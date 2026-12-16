import 'dart:convert';
import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:rondon/core/error/failures.dart';
import 'package:rondon/core/utils/app_logger.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/database/schedule_exception_normalizer.dart';

class BackupFileInfo {
  final String path;
  final DateTime createdAt;
  final int sizeBytes;

  const BackupFileInfo({
    required this.path,
    required this.createdAt,
    required this.sizeBytes,
  });

  String get fileName => p.basename(path);
}

/// JSON snapshot backup. It copies every application table, restores inside a
/// single transaction and rebuilds balances from the ledger, so importing the
/// same file twice ends in the same state.
class BackupService {
  static const formatName = 'rondon-backup';
  static const formatVersion = 1;

  static const _tables = [
    'app_settings',
    'shift_templates',
    'base_squads',
    'neighbors',
    'scheduled_shifts',
    'shift_assignments',
    'balance_ledger_records',
    'schedule_change_log',
    'schedule_exceptions',
  ];

  static const _deleteOrder = [
    'schedule_change_log',
    'schedule_exceptions',
    'balance_ledger_records',
    'shift_assignments',
    'scheduled_shifts',
    'neighbors',
    'base_squads',
    'shift_templates',
    'app_settings',
  ];

  final AppDatabase appDatabase;
  final DateTime Function() _now;

  BackupService({required this.appDatabase, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  Future<Either<Failure, BackupFileInfo>> createBackup() async {
    try {
      final db = await appDatabase.database;
      final tables = <String, Object?>{};
      await db.transaction((txn) async {
        for (final table in _tables) {
          final rows = await txn.query(table);
          tables[table] = rows
              .map((row) => Map<String, Object?>.from(row))
              .toList();
        }
      });

      final now = _now();
      final currentVersion = await _schemaVersion(db);
      final payload = {
        'format': formatName,
        'formatVersion': formatVersion,
        'schemaVersion': currentVersion,
        'exportedAt': now.toUtc().toIso8601String(),
        'tables': tables,
      };

      final directory = await _backupDirectory(db.path);
      final stamp =
          '${now.year.toString().padLeft(4, '0')}'
          '${now.month.toString().padLeft(2, '0')}'
          '${now.day.toString().padLeft(2, '0')}-'
          '${now.hour.toString().padLeft(2, '0')}'
          '${now.minute.toString().padLeft(2, '0')}'
          '${now.second.toString().padLeft(2, '0')}'
          '-${now.microsecond.toString().padLeft(6, '0')}';
      final file = await _claimBackupFile(directory, stamp);
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(payload),
      );

      AppLogger.create('BACKUP', 'Backup written to ${file.path}');
      return Right(
        BackupFileInfo(
          path: file.path,
          createdAt: now,
          sizeBytes: await file.length(),
        ),
      );
    } catch (e) {
      return Left(DatabaseFailure('No se pudo crear la copia: $e'));
    }
  }

  /// Creates a fresh snapshot and copies it to [targetPath]. Used by the file
  /// picker so the user can keep a copy outside the app data directory.
  Future<Either<Failure, BackupFileInfo>> exportToFile(
    String targetPath,
  ) async {
    final created = await createBackup();
    return created.fold((failure) async => Left(failure), (info) async {
      try {
        final target = await File(info.path).copy(targetPath);
        return Right(
          BackupFileInfo(
            path: target.path,
            createdAt: info.createdAt,
            sizeBytes: await target.length(),
          ),
        );
      } catch (e) {
        return Left(DatabaseFailure('No se pudo exportar la copia: $e'));
      }
    });
  }

  Future<Either<Failure, List<BackupFileInfo>>> listBackups() async {
    try {
      final db = await appDatabase.database;
      final directory = await _backupDirectory(db.path);
      final files =
          directory
              .listSync()
              .whereType<File>()
              .where((file) => file.path.toLowerCase().endsWith('.json'))
              .toList()
            ..sort(
              (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
            );
      return Right(
        files
            .map(
              (file) => BackupFileInfo(
                path: file.path,
                createdAt: file.statSync().modified,
                sizeBytes: file.statSync().size,
              ),
            )
            .toList(),
      );
    } catch (e) {
      return Left(DatabaseFailure('No se pudieron listar las copias: $e'));
    }
  }

  Future<Either<Failure, void>> restoreBackup(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) {
        return const Left(
          ValidationFailure('La copia seleccionada no existe.'),
        );
      }
      final decoded = jsonDecode(await file.readAsString());
      final db = await appDatabase.database;
      final currentVersion = await _schemaVersion(db);
      final payload = _validatePayload(decoded, currentVersion);
      payload['schedule_exceptions'] = normalizeScheduleExceptionRows(
        payload['schedule_exceptions']!,
      );

      // Always leave a local escape hatch before replacing the database.
      final safety = await createBackup();
      final safetyFailure = safety.fold<Failure?>(
        (failure) => failure,
        (_) => null,
      );
      if (safetyFailure != null) {
        return Left(
          ValidationFailure(
            'No se pudo crear la copia previa a la restauración: '
            '${safetyFailure.message}',
          ),
        );
      }

      await db.transaction((txn) async {
        for (final table in _deleteOrder) {
          await txn.delete(table);
        }
        for (final table in _tables) {
          final rows = payload[table]!;
          for (final row in rows) {
            final values = Map<String, Object?>.from(row);
            if (table == 'neighbors') {
              // Balances are rebuilt from the ledger after the import.
              values['balance'] = 0;
            }
            await txn.insert(table, values);
          }
        }
        await txn.rawUpdate('''
          UPDATE scheduled_shifts
          SET display_order = COALESCE(display_order, (
            SELECT display_order FROM shift_templates
            WHERE id = scheduled_shifts.shift_template_id
          ))
        ''');
        await txn.rawUpdate('''
          UPDATE schedule_change_log
          SET shift_snapshot_id = COALESCE(shift_snapshot_id, shift_id),
              target_shift_snapshot_id = COALESCE(
                target_shift_snapshot_id, target_shift_id
              )
        ''');
        await appDatabase.ensureSettingsDefaults(txn);
        await txn.rawUpdate('''
          UPDATE neighbors
          SET balance = COALESCE((
            SELECT SUM(l.delta)
            FROM balance_ledger_records l
            WHERE l.neighbor_id = neighbors.id
          ), 0)
        ''');
      });

      final payloadVersion = decoded['schemaVersion'];
      AppLogger.update(
        'BACKUP',
        'Restored backup ${p.basename(path)} (schema $payloadVersion)',
      );
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure('No se pudo restaurar la copia: $e'));
    }
  }

  Map<String, List<Map<String, Object?>>> _validatePayload(
    Object? decoded,
    int currentSchemaVersion,
  ) {
    if (decoded is! Map) {
      throw const FormatException('El archivo no es una copia de Rondón.');
    }
    if (decoded['format'] != formatName) {
      throw const FormatException('El archivo no tiene el formato de Rondón.');
    }
    final version = decoded['formatVersion'];
    if (version is! int || version > formatVersion) {
      throw const FormatException('La versión de la copia no es compatible.');
    }
    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int || schemaVersion > currentSchemaVersion) {
      throw const FormatException(
        'La copia viene de una versión más nueva de la aplicación.',
      );
    }
    final tables = decoded['tables'];
    if (tables is! Map) {
      throw const FormatException('La copia no contiene tablas.');
    }

    final result = <String, List<Map<String, Object?>>>{};
    for (final table in _tables) {
      final rows = tables[table];
      if (rows is! List) {
        throw FormatException('La copia no contiene la tabla "$table".');
      }
      result[table] = rows.map((row) {
        if (row is! Map) {
          throw FormatException('Fila inválida en la tabla "$table".');
        }
        return Map<String, Object?>.from(row);
      }).toList();
    }
    return result;
  }

  Future<File> _claimBackupFile(Directory directory, String stamp) async {
    for (var attempt = 0; ; attempt++) {
      final suffix = attempt == 0 ? '' : '-$attempt';
      final candidate = File(
        p.join(directory.path, 'rondon-backup-$stamp$suffix.json'),
      );
      try {
        await candidate.create(exclusive: true);
        return candidate;
      } on FileSystemException {
        if (await candidate.exists()) continue;
        rethrow;
      }
    }
  }

  Future<Directory> _backupDirectory(String databasePath) async {
    final directory = Directory(p.join(p.dirname(databasePath), 'backups'));
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<int> _schemaVersion(Database db) async {
    final rows = await db.rawQuery('PRAGMA user_version');
    return (rows.first.values.first as num).toInt();
  }
}
