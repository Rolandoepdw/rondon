import 'dart:io';

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:rondon/core/utils/app_logger.dart';
import 'package:rondon/database/schedule_exception_normalizer.dart';

/// Raised when a legacy migration cannot reconcile data without losing a
/// decision or an accounting movement. The message is user-facing and the
/// migration transaction rolls back, leaving the original database untouched.
class MigrationConflictException implements Exception {
  final String message;

  const MigrationConflictException(this.message);

  @override
  String toString() => message;
}

class AppDatabase {
  static final AppDatabase instance = AppDatabase._init();
  static Database? _database;
  static Future<Database>? _initFuture;

  /// Test seam. When set, the database opens at this exact path.
  static String? databasePathOverride;

  AppDatabase._init();

  Future<String> activePath() async =>
      databasePathOverride ?? await resolveDefaultDatabasePath();

  Future<Database> get database async {
    // 1. Return existing instance if already opened
    if (_database != null) return _database!;

    // 2. If initialization is already in progress, wait for it
    if (_initFuture != null) return _initFuture!;

    // 3. Otherwise, start initialization and store the future
    _initFuture = _initDB();

    try {
      _database = await _initFuture;
      return _database!;
    } finally {
      // Clear future once done (success or error)
      _initFuture = null;
    }
  }

  Future<Database> _initDB() async {
    try {
      final path = await activePath();
      AppLogger.read('DATABASE', 'Connecting to database at: $path');

      return await openDatabase(
        path,
        version: 9,
        onCreate: _createDB,
        onUpgrade: _onUpgrade,
        onConfigure: _onConfigure,
      );
    } catch (e) {
      AppLogger.error('DATABASE', 'Initialization failed', e);
      rethrow;
    }
  }

  /// Desktop builds must not keep the only copy of the community history under
  /// `.dart_tool` (which `flutter clean` deletes). Android/iOS keep using the
  /// platform database directory.
  static Future<String> resolveDefaultDatabasePath({
    String? windowsBase,
    bool migrateLegacy = true,
  }) async {
    if (Platform.isWindows) {
      final base =
          windowsBase ??
          Platform.environment['APPDATA'] ??
          Directory.current.path;
      final directory = Directory(join(base, 'Rondon'));
      await directory.create(recursive: true);
      final target = join(directory.path, 'rondon.db');
      if (migrateLegacy) await _migrateLegacyDesktopDatabase(target);
      return target;
    }
    if (Platform.isMacOS) {
      final home = Platform.environment['HOME'];
      if (home != null) {
        final directory = Directory(
          join(home, 'Library', 'Application Support', 'Rondon'),
        );
        await directory.create(recursive: true);
        final target = join(directory.path, 'rondon.db');
        await _migrateLegacyDesktopDatabase(target);
        return target;
      }
    }
    if (Platform.isLinux) {
      final base =
          Platform.environment['XDG_DATA_HOME'] ??
          join(Platform.environment['HOME'] ?? '', '.local', 'share');
      final directory = Directory(join(base, 'rondon'));
      await directory.create(recursive: true);
      final target = join(directory.path, 'rondon.db');
      await _migrateLegacyDesktopDatabase(target);
      return target;
    }
    final databasesPath = await getDatabasesPath();
    return join(databasesPath, 'rondon.db');
  }

  static Future<void> _migrateLegacyDesktopDatabase(String target) async {
    try {
      final targetFile = File(target);
      if (targetFile.existsSync()) return;
      final legacy = File(join(await getDatabasesPath(), 'rondon.db'));
      if (legacy.existsSync()) {
        await legacy.copy(target);
        AppLogger.info('DATABASE', 'Migrated legacy database to $target');
      }
    } catch (e) {
      AppLogger.error('DATABASE', 'Legacy database migration skipped', e);
    }
  }

  Future _onUpgrade(Database db, int oldVersion, int newVersion) async {
    AppLogger.update(
      'DATABASE',
      'Upgrading version: $oldVersion -> $newVersion',
    );

    if (oldVersion < 2) {
      AppLogger.update(
        'DATABASE',
        'Migrating schema to v2 (updating constraints to English values)',
      );
      await db.execute('DROP TABLE IF EXISTS balance_ledger_records');
      await db.execute('DROP TABLE IF EXISTS shift_assignments');
      await db.execute('DROP TABLE IF EXISTS scheduled_shifts');
      await db.execute('DROP TABLE IF EXISTS neighbors');
      await db.execute('DROP TABLE IF EXISTS base_squads');
      await db.execute('DROP TABLE IF EXISTS shift_templates');
      await db.execute('DROP TABLE IF EXISTS app_settings');
      await _createDB(db, newVersion);
      return;
    }

    if (oldVersion < 3) {
      AppLogger.update(
        'DATABASE',
        'Migrating schema to v3 (one shift per template per day)',
      );
      await _consolidateDuplicateShifts(db);
      await db.execute('''
        CREATE UNIQUE INDEX IF NOT EXISTS idx_shifts_date_template
        ON scheduled_shifts(date, shift_template_id)
      ''');
    }

    if (oldVersion < 4) {
      AppLogger.update(
        'DATABASE',
        'Migrating schema to v4 (manual change log)',
      );
      await _createChangeLog(db);
    }

    if (oldVersion < 5) {
      AppLogger.update(
        'DATABASE',
        'Migrating schema to v5 (ledger triggers and indexes)',
      );
      // Legacy v2 schema snapshots did not always carry the three triggers.
      // Drop the update trigger and any partial pair; the shared helper below
      // recreates the complete, current set.
      await db.execute('DROP TRIGGER IF EXISTS trg_ledger_ai');
      await db.execute('DROP TRIGGER IF EXISTS trg_ledger_ad');
      await db.execute('DROP TRIGGER IF EXISTS trg_ledger_au');
    }

    if (oldVersion < 6) {
      AppLogger.update(
        'DATABASE',
        'Migrating schema to v6 (template snapshots, exceptions, audit reopen)',
      );
      await _migrateTemplateSnapshots(db);
      await _migrateChangeLogV6(db);
      await _createExceptions(db);
      await db.execute('''
        UPDATE app_settings
        SET value = '1'
        WHERE key = 'min_days_between_shifts'
          AND CAST(value AS INTEGER) < 1
      ''');
    }

    if (oldVersion < 7) {
      AppLogger.update(
        'DATABASE',
        'Migrating schema to v7 (change log survives shift deletion)',
      );
      await _migrateChangeLogV7(db);
    }

    if (oldVersion < 8) {
      AppLogger.update(
        'DATABASE',
        'Migrating schema to v8 (notification settings)',
      );
      await ensureSettingsDefaults(db);
    }

    if (oldVersion < 9) {
      AppLogger.update(
        'DATABASE',
        'Migrating schema to v9 (order snapshot, log snapshot ids, exceptions)',
      );
      await _migrateV9(db);
    }

    // Every migrated database must end with the same ledger triggers and
    // indexes as a freshly created one. Reconcile balances once the triggers
    // are in place so legacy drift cannot survive the upgrade.
    await _ensureLedgerTriggers(db);
    await _ensureIndexes(db);
    await _reconcileLedgerBalances(db);
  }

  Future _consolidateDuplicateShifts(Database db) async {
    final groups = await db.rawQuery('''
      SELECT date, shift_template_id
      FROM scheduled_shifts
      GROUP BY date, shift_template_id
      HAVING COUNT(*) > 1
    ''');
    for (final group in groups) {
      final rows = await db.query(
        'scheduled_shifts',
        columns: ['id', 'status'],
        where: 'date = ? AND shift_template_id = ?',
        whereArgs: [group['date'], group['shift_template_id']],
        orderBy: 'rowid ASC',
      );
      if (rows.length < 2) continue;
      final keepId = rows.first['id'] as String;
      final hadAudit = rows.any((row) => row['status'] == 'AUDITADO');
      for (final duplicate in rows.skip(1)) {
        final duplicateId = duplicate['id'] as String;
        await _mergeDuplicateAssignments(db, keepId, duplicateId);
        await db.update(
          'balance_ledger_records',
          {'scheduled_shift_id': keepId},
          where: 'scheduled_shift_id = ?',
          whereArgs: [duplicateId],
        );
        await db.delete(
          'scheduled_shifts',
          where: 'id = ?',
          whereArgs: [duplicateId],
        );
      }
      if (hadAudit) {
        final pending = await db.query(
          'shift_assignments',
          columns: ['id'],
          where: 'scheduled_shift_id = ? AND attendance_status = ?',
          whereArgs: [keepId, 'PENDIENTE'],
          limit: 1,
        );
        await db.update(
          'shift_assignments',
          {'balance_impacted': 1},
          where: 'scheduled_shift_id = ? AND attendance_status != ?',
          whereArgs: [keepId, 'PENDIENTE'],
        );
        // Never leave a closed audit with undecided attendance. A duplicate
        // audited shift with pending rows downgrades so the operator can see
        // and close it through the normal audit flow.
        final status = pending.isNotEmpty
            ? await _legacyCoverageStatus(db, keepId)
            : 'AUDITADO';
        await db.update(
          'scheduled_shifts',
          {'status': status},
          where: 'id = ?',
          whereArgs: [keepId],
        );
      }
    }
  }

  Future<String> _legacyCoverageStatus(Database db, String shiftId) async {
    final rows = await db.rawQuery(
      '''
      SELECT t.target_quota AS quota,
             t.min_active_profiles AS min_active,
             (SELECT COUNT(*) FROM shift_assignments a
               WHERE a.scheduled_shift_id = s.id
                 AND a.attendance_status != 'FALTA') AS effective,
             (SELECT COUNT(*) FROM shift_assignments a
               WHERE a.scheduled_shift_id = s.id
                 AND a.attendance_status != 'FALTA'
                 AND a.effective_operational_profile = 'ACTIVE') AS active
      FROM scheduled_shifts s
      LEFT JOIN shift_templates t ON t.id = s.shift_template_id
      WHERE s.id = ?
    ''',
      [shiftId],
    );
    if (rows.isEmpty) return 'DEFICIT_OPERATIVO';
    final row = rows.first;
    final quota = (row['quota'] as num?)?.toInt() ?? 0;
    final minActive = (row['min_active'] as num?)?.toInt() ?? 0;
    final effective = (row['effective'] as num?)?.toInt() ?? 0;
    final active = (row['active'] as num?)?.toInt() ?? 0;
    return effective >= quota && active >= minActive
        ? 'REPLANIFICADO'
        : 'DEFICIT_OPERATIVO';
  }

  Future _mergeDuplicateAssignments(
    Database db,
    String keepId,
    String duplicateId,
  ) async {
    final duplicateAssignments = await db.query(
      'shift_assignments',
      where: 'scheduled_shift_id = ?',
      whereArgs: [duplicateId],
    );
    final handledNeighbors = <String>{};
    for (final assignment in duplicateAssignments) {
      final neighborId = assignment['neighbor_id'] as String;
      handledNeighbors.add(neighborId);
      final existing = await db.query(
        'shift_assignments',
        where: 'scheduled_shift_id = ? AND neighbor_id = ?',
        whereArgs: [keepId, neighborId],
        limit: 1,
      );
      if (existing.isEmpty) {
        await db.update(
          'shift_assignments',
          {'scheduled_shift_id': keepId},
          where: 'id = ?',
          whereArgs: [assignment['id']],
        );
        await _moveLedgerRows(db, duplicateId, keepId, neighborId);
        continue;
      }

      final keeper = existing.first;
      final keeperStatus =
          keeper['attendance_status'] as String? ?? 'PENDIENTE';
      final duplicateStatus =
          assignment['attendance_status'] as String? ?? 'PENDIENTE';
      final keeperPending = keeperStatus == 'PENDIENTE';
      final duplicatePending = duplicateStatus == 'PENDIENTE';
      final transferDecision = keeperPending && !duplicatePending;
      var ledgerKeeper = keeper;
      if (transferDecision) {
        final substituteFlag = assignment['is_substitute'] as int? ?? 0;
        final effectiveProfile =
            assignment['effective_operational_profile'] ??
            keeper['effective_operational_profile'] ??
            'ACTIVE';
        await db.update(
          'shift_assignments',
          {
            'attendance_status': duplicateStatus,
            'balance_impacted': 1,
            'is_substitute': substituteFlag,
            'substitute_for_neighbor_id':
                assignment['substitute_for_neighbor_id'],
            'effective_operational_profile': effectiveProfile,
          },
          where: 'id = ?',
          whereArgs: [keeper['id']],
        );
        ledgerKeeper = <String, Object?>{
          ...keeper,
          'attendance_status': duplicateStatus,
          'is_substitute': substituteFlag,
          'substitute_for_neighbor_id':
              assignment['substitute_for_neighbor_id'],
          'effective_operational_profile': effectiveProfile,
        };
      } else if (!keeperPending &&
          !duplicatePending &&
          keeperStatus != duplicateStatus) {
        throw MigrationConflictException(
          'No se puede actualizar la base de datos: el turno $keepId tiene '
          'decisiones de asistencia incompatibles para el vecino '
          '$neighborId. Los datos originales se conservan; guarda una copia '
          'de la base antes de repararlos.',
        );
      }

      await _reconcileDuplicateLedger(
        db,
        keepId: keepId,
        duplicateId: duplicateId,
        neighborId: neighborId,
        keeperAssignment: ledgerKeeper,
        preferDuplicateLedger: transferDecision,
      );
      await db.delete(
        'shift_assignments',
        where: 'id = ?',
        whereArgs: [assignment['id']],
      );
    }

    // Ledger rows without a matching duplicate assignment still move to the
    // kept shift; if the keeper has an assignment for that neighbor, reconcile
    // against it instead of blindly adding a second impact.
    final remainingRows = await db.query(
      'balance_ledger_records',
      columns: ['neighbor_id'],
      where: 'scheduled_shift_id = ?',
      whereArgs: [duplicateId],
      distinct: true,
    );
    for (final row in remainingRows) {
      final neighborId = row['neighbor_id'];
      if (neighborId is! String || handledNeighbors.contains(neighborId)) {
        continue;
      }
      final keeperRows = await db.query(
        'shift_assignments',
        where: 'scheduled_shift_id = ? AND neighbor_id = ?',
        whereArgs: [keepId, neighborId],
        limit: 1,
      );
      if (keeperRows.isEmpty) {
        await _moveLedgerRows(db, duplicateId, keepId, neighborId);
        continue;
      }
      await _reconcileDuplicateLedger(
        db,
        keepId: keepId,
        duplicateId: duplicateId,
        neighborId: neighborId,
        keeperAssignment: keeperRows.first,
        preferDuplicateLedger: false,
      );
    }
  }

  Future<void> _reconcileDuplicateLedger(
    Database db, {
    required String keepId,
    required String duplicateId,
    required String neighborId,
    required Map<String, Object?> keeperAssignment,
    required bool preferDuplicateLedger,
  }) async {
    final desired = _expectedLedgerNet(keeperAssignment);
    final keeperNet = await _ledgerNet(db, keepId, neighborId);
    final duplicateNet = await _ledgerNet(db, duplicateId, neighborId);
    if (keeperNet + duplicateNet == desired) {
      await _moveLedgerRows(db, duplicateId, keepId, neighborId);
      return;
    }
    final primaryNet = preferDuplicateLedger ? duplicateNet : keeperNet;
    if (primaryNet == desired) {
      if (preferDuplicateLedger) {
        await _deleteLedgerRows(db, keepId, neighborId);
        await _moveLedgerRows(db, duplicateId, keepId, neighborId);
      } else {
        await _deleteLedgerRows(db, duplicateId, neighborId);
      }
      return;
    }
    final fallbackNet = preferDuplicateLedger ? keeperNet : duplicateNet;
    if (fallbackNet == desired) {
      if (preferDuplicateLedger) {
        await _deleteLedgerRows(db, duplicateId, neighborId);
      } else {
        await _deleteLedgerRows(db, keepId, neighborId);
        await _moveLedgerRows(db, duplicateId, keepId, neighborId);
      }
      return;
    }
    throw MigrationConflictException(
      'No se puede actualizar la base de datos: el turno $keepId tiene '
      'movimientos de balance incompatibles para el vecino $neighborId. '
      'Los datos originales se conservan; guarda una copia de la base antes '
      'de repararlos.',
    );
  }

  int _expectedLedgerNet(Map<String, Object?> assignment) {
    final status = assignment['attendance_status'] as String? ?? 'PENDIENTE';
    if (status == 'FALTA') return -1;
    if (status == 'PRESENTE') {
      return (assignment['is_substitute'] as int? ?? 0) == 1 ? 1 : 0;
    }
    return 0;
  }

  Future<int> _ledgerNet(Database db, String shiftId, String neighborId) async {
    final rows = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(delta), 0) AS net
      FROM balance_ledger_records
      WHERE scheduled_shift_id = ? AND neighbor_id = ?
    ''',
      [shiftId, neighborId],
    );
    return (rows.first['net'] as num?)?.toInt() ?? 0;
  }

  Future<void> _moveLedgerRows(
    Database db,
    String fromShiftId,
    String toShiftId,
    String neighborId,
  ) async {
    await db.update(
      'balance_ledger_records',
      {'scheduled_shift_id': toShiftId},
      where: 'scheduled_shift_id = ? AND neighbor_id = ?',
      whereArgs: [fromShiftId, neighborId],
    );
  }

  Future<void> _deleteLedgerRows(
    Database db,
    String shiftId,
    String neighborId,
  ) async {
    await db.delete(
      'balance_ledger_records',
      where: 'scheduled_shift_id = ? AND neighbor_id = ?',
      whereArgs: [shiftId, neighborId],
    );
  }

  Future _migrateV9(Database db) async {
    try {
      await db.execute(
        'ALTER TABLE scheduled_shifts ADD COLUMN display_order INTEGER',
      );
    } catch (_) {
      // Already present.
    }
    await db.execute('''
      UPDATE scheduled_shifts
      SET display_order = COALESCE(display_order, (
        SELECT display_order FROM shift_templates
        WHERE id = scheduled_shifts.shift_template_id
      ))
    ''');

    try {
      await db.execute(
        'ALTER TABLE schedule_change_log ADD COLUMN shift_snapshot_id TEXT',
      );
    } catch (_) {}
    try {
      await db.execute(
        'ALTER TABLE schedule_change_log ADD COLUMN target_shift_snapshot_id TEXT',
      );
    } catch (_) {}
    await db.execute('''
      UPDATE schedule_change_log
      SET shift_snapshot_id = COALESCE(shift_snapshot_id, shift_id),
          target_shift_snapshot_id = COALESCE(
            target_shift_snapshot_id, target_shift_id
          )
    ''');

    // A global exception and a template-specific one for the same date
    // overlap. Normalize with the same pure rule used by backup restore.
    final exceptionRows = await db.query(
      'schedule_exceptions',
      orderBy: 'rowid ASC',
    );
    final normalized = normalizeScheduleExceptionRows(exceptionRows);
    if (normalized.length != exceptionRows.length) {
      await db.delete('schedule_exceptions');
      for (final row in normalized) {
        await db.insert('schedule_exceptions', row);
      }
    }
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_exceptions_unique
      ON schedule_exceptions(date, COALESCE(shift_template_id, '*'))
    ''');
  }

  Future<void> _ensureLedgerTriggers(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_ledger_ai AFTER INSERT ON balance_ledger_records BEGIN
        UPDATE neighbors SET balance = balance + NEW.delta WHERE id = NEW.neighbor_id;
      END;
    ''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_ledger_ad AFTER DELETE ON balance_ledger_records BEGIN
        UPDATE neighbors SET balance = balance - OLD.delta WHERE id = OLD.neighbor_id;
      END;
    ''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_ledger_au AFTER UPDATE ON balance_ledger_records BEGIN
        UPDATE neighbors SET balance = balance - OLD.delta WHERE id = OLD.neighbor_id;
        UPDATE neighbors SET balance = balance + NEW.delta WHERE id = NEW.neighbor_id;
      END;
    ''');
  }

  Future<void> _ensureIndexes(DatabaseExecutor db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_shifts_date ON scheduled_shifts(date)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_shifts_date_template '
      'ON scheduled_shifts(date, shift_template_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_assignments_neighbor '
      'ON shift_assignments(neighbor_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_assignments_shift '
      'ON shift_assignments(scheduled_shift_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_assignments_neighbor_shift '
      'ON shift_assignments(neighbor_id, scheduled_shift_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_neighbors_balance '
      'ON neighbors(balance)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_neighbors_active '
      'ON neighbors(is_active)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ledger_neighbor '
      'ON balance_ledger_records(neighbor_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ledger_shift '
      'ON balance_ledger_records(scheduled_shift_id)',
    );
  }

  Future<void> _reconcileLedgerBalances(DatabaseExecutor db) async {
    final mismatches = await db.rawQuery('''
      SELECT COUNT(*) AS total
      FROM neighbors n
      WHERE n.balance != COALESCE((
        SELECT SUM(l.delta)
        FROM balance_ledger_records l
        WHERE l.neighbor_id = n.id
      ), 0)
    ''');
    final count = (mismatches.first['total'] as num?)?.toInt() ?? 0;
    if (count == 0) return;
    AppLogger.update(
      'DATABASE',
      'Reconciling $count neighbor balances from the ledger history',
    );
    await db.rawUpdate('''
      UPDATE neighbors
      SET balance = COALESCE((
        SELECT SUM(l.delta)
        FROM balance_ledger_records l
        WHERE l.neighbor_id = neighbors.id
      ), 0)
    ''');
  }

  /// Ensures every setting key added by later schema versions exists. Safe to
  /// call inside a restore transaction: missing keys are inserted, existing
  /// values are preserved.
  Future<void> ensureSettingsDefaults(DatabaseExecutor db) async {
    await db.execute('''
      INSERT OR IGNORE INTO app_settings (key, value, description) VALUES
      ('min_days_between_shifts', '3', 'Días mínimos de descanso entre turnos para un mismo vecino'),
      ('allow_under_quota', '1', 'Permite cerrar guardias con déficit de personal (1=Sí, 0=No)'),
      ('notification_time_morning', '08:00', 'Horario de envío de recordatorio matutino (HH:mm)'),
      ('notification_time_evening', '20:00', 'Horario de envío de recordatorio nocturno (HH:mm)'),
      ('notifications_enabled', '1', 'Activa los recordatorios locales'),
      ('reminder_morning_enabled', '1', 'Recordatorio matutino de auditorías pendientes'),
      ('reminder_evening_enabled', '1', 'Recordatorio nocturno de la guardia de hoy')
    ''');
  }

  Future _migrateChangeLogV7(Database db) async {
    await db.execute('DROP INDEX IF EXISTS idx_change_log_shift');
    await db.execute('DROP INDEX IF EXISTS idx_change_log_created');
    await db.execute(
      'ALTER TABLE schedule_change_log RENAME TO schedule_change_log_v6',
    );
    await _createChangeLog(db);
    await db.execute('''
      INSERT INTO schedule_change_log (
        id, action, shift_id, neighbor_id, target_shift_id,
        target_neighbor_id, reason, violations, created_at,
        shift_date, shift_template_id, shift_template_name,
        target_shift_date, target_shift_template_id, target_shift_template_name
      )
      SELECT l.id, l.action, l.shift_id, l.neighbor_id, l.target_shift_id,
             l.target_neighbor_id, l.reason, l.violations, l.created_at,
             s.date, s.shift_template_id, COALESCE(s.template_name, t.name),
             ts.date, ts.shift_template_id, COALESCE(ts.template_name, tt.name)
      FROM schedule_change_log_v6 l
      LEFT JOIN scheduled_shifts s ON s.id = l.shift_id
      LEFT JOIN shift_templates t ON t.id = s.shift_template_id
      LEFT JOIN scheduled_shifts ts ON ts.id = l.target_shift_id
      LEFT JOIN shift_templates tt ON tt.id = ts.shift_template_id
    ''');
    await db.execute('DROP TABLE schedule_change_log_v6');
  }

  Future _migrateTemplateSnapshots(Database db) async {
    for (final column in [
      'template_name TEXT',
      'start_time TEXT',
      'end_time TEXT',
      'target_quota INTEGER',
      'min_active_profiles INTEGER',
      'allowed_gender TEXT',
    ]) {
      try {
        await db.execute('ALTER TABLE scheduled_shifts ADD COLUMN $column');
      } catch (_) {
        // Column already present in a partially migrated database.
      }
    }
    await db.execute('''
      UPDATE scheduled_shifts
      SET template_name = COALESCE(template_name, (
            SELECT name FROM shift_templates WHERE id = scheduled_shifts.shift_template_id
          )),
          start_time = COALESCE(start_time, (
            SELECT start_time FROM shift_templates WHERE id = scheduled_shifts.shift_template_id
          )),
          end_time = COALESCE(end_time, (
            SELECT end_time FROM shift_templates WHERE id = scheduled_shifts.shift_template_id
          )),
          target_quota = COALESCE(target_quota, (
            SELECT target_quota FROM shift_templates WHERE id = scheduled_shifts.shift_template_id
          )),
          min_active_profiles = COALESCE(min_active_profiles, (
            SELECT min_active_profiles FROM shift_templates WHERE id = scheduled_shifts.shift_template_id
          )),
          allowed_gender = COALESCE(allowed_gender, (
            SELECT allowed_gender FROM shift_templates WHERE id = scheduled_shifts.shift_template_id
          ))
    ''');
  }

  Future _migrateChangeLogV6(Database db) async {
    await db.execute('DROP INDEX IF EXISTS idx_change_log_shift');
    await db.execute('DROP INDEX IF EXISTS idx_change_log_created');
    await db.execute(
      'ALTER TABLE schedule_change_log RENAME TO schedule_change_log_v5',
    );
    await _createChangeLog(db);
    await db.execute('''
      INSERT INTO schedule_change_log (
        id, action, shift_id, neighbor_id, target_shift_id,
        target_neighbor_id, reason, violations, created_at
      )
      SELECT id, action, shift_id, neighbor_id, target_shift_id,
             target_neighbor_id, reason, violations, created_at
      FROM schedule_change_log_v5
    ''');
    await db.execute('DROP TABLE schedule_change_log_v5');
  }

  Future _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
    AppLogger.info('DATABASE', 'Foreign keys constraint enabled');
  }

  Future _createDB(Database db, int version) async {
    AppLogger.create('DATABASE', 'Creating tables for version $version');
    try {
      // 1. Global System Configuration
      await db.execute('''
        CREATE TABLE app_settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL,
          description TEXT
        )
      ''');

      await db.execute('''
        INSERT INTO app_settings (key, value, description) VALUES
        ('min_days_between_shifts', '3', 'Días mínimos de descanso entre turnos para un mismo vecino'),
        ('allow_under_quota', '1', 'Permite cerrar guardias con déficit de personal (1=Sí, 0=No)'),
        ('notification_time_morning', '08:00', 'Horario de envío de recordatorio matutino (HH:mm)'),
        ('notification_time_evening', '20:00', 'Horario de envío de recordatorio nocturno (HH:mm)'),
        ('notifications_enabled', '1', 'Activa los recordatorios locales'),
        ('reminder_morning_enabled', '1', 'Recordatorio matutino de auditorías pendientes'),
        ('reminder_evening_enabled', '1', 'Recordatorio nocturno de la guardia de hoy')
      ''');

      // 2. Shift Templates
      await db.execute('''
        CREATE TABLE shift_templates (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          start_time TEXT NOT NULL,
          end_time TEXT NOT NULL,
          allowed_gender TEXT NOT NULL CHECK (allowed_gender IN ('FEMALE_ONLY', 'MALE_ONLY', 'MIXED')),
          target_quota INTEGER NOT NULL CHECK (target_quota > 0),
          min_active_profiles INTEGER NOT NULL DEFAULT 1 CHECK (min_active_profiles >= 0),
          display_order INTEGER NOT NULL DEFAULT 0,
          is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1))
        )
      ''');

      // 3. Base Squads
      await db.execute('''
        CREATE TABLE base_squads (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          shift_template_id TEXT,
          created_at TEXT NOT NULL DEFAULT (datetime('now')),
          FOREIGN KEY (shift_template_id) REFERENCES shift_templates(id) ON DELETE SET NULL
        )
      ''');

      // 4. Neighbors
      await db.execute('''
        CREATE TABLE neighbors (
          id TEXT PRIMARY KEY,
          full_name TEXT NOT NULL,
          phone TEXT,
          gender TEXT NOT NULL CHECK (gender IN ('MALE', 'FEMALE')),
          operational_profile TEXT NOT NULL CHECK (operational_profile IN ('ACTIVE', 'SUPPORT')),
          base_squad_id TEXT,
          balance INTEGER NOT NULL DEFAULT 0,
          is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
          notes TEXT,
          created_at TEXT NOT NULL DEFAULT (datetime('now')),
          FOREIGN KEY (base_squad_id) REFERENCES base_squads(id) ON DELETE SET NULL
        )
      ''');

      // 5. Scheduled Shifts
      await db.execute('''
        CREATE TABLE scheduled_shifts (
          id TEXT PRIMARY KEY,
          date TEXT NOT NULL,
          shift_template_id TEXT NOT NULL,
          template_name TEXT,
          start_time TEXT,
          end_time TEXT,
          target_quota INTEGER,
          min_active_profiles INTEGER,
          allowed_gender TEXT,
          display_order INTEGER,
          status TEXT NOT NULL CHECK (status IN ('PLANIFICADO', 'REPLANIFICADO', 'EN_CURSO', 'AUDITADO', 'DEFICIT_OPERATIVO')),
          notes TEXT,
          created_at TEXT NOT NULL DEFAULT (datetime('now')),
          FOREIGN KEY (shift_template_id) REFERENCES shift_templates(id) ON DELETE RESTRICT
        )
      ''');

      // 6. Shift Assignments
      await db.execute('''
        CREATE TABLE shift_assignments (
          id TEXT PRIMARY KEY,
          scheduled_shift_id TEXT NOT NULL,
          neighbor_id TEXT NOT NULL,
          is_substitute INTEGER NOT NULL DEFAULT 0 CHECK (is_substitute IN (0, 1)),
          substitute_for_neighbor_id TEXT,
          attendance_status TEXT NOT NULL DEFAULT 'PENDIENTE' CHECK (attendance_status IN ('PENDIENTE', 'PRESENTE', 'FALTA')),
          effective_operational_profile TEXT NOT NULL CHECK (effective_operational_profile IN ('ACTIVE', 'SUPPORT')),
          balance_impacted INTEGER NOT NULL DEFAULT 0 CHECK (balance_impacted IN (0, 1)),
          created_at TEXT NOT NULL DEFAULT (datetime('now')),
          FOREIGN KEY (scheduled_shift_id) REFERENCES scheduled_shifts(id) ON DELETE CASCADE,
          FOREIGN KEY (neighbor_id) REFERENCES neighbors(id) ON DELETE RESTRICT,
          FOREIGN KEY (substitute_for_neighbor_id) REFERENCES neighbors(id) ON DELETE SET NULL,
          UNIQUE(scheduled_shift_id, neighbor_id),
          CHECK (
            (is_substitute = 0 AND substitute_for_neighbor_id IS NULL) OR
            (is_substitute = 1 AND substitute_for_neighbor_id IS NOT NULL)
          )
        )
      ''');

      // 7. Balance Ledger Records (Protected against CASCADE delete to preserve accounting history)
      await db.execute('''
        CREATE TABLE balance_ledger_records (
          id TEXT PRIMARY KEY,
          neighbor_id TEXT NOT NULL,
          scheduled_shift_id TEXT,
          delta INTEGER NOT NULL CHECK (delta != 0),
          reason TEXT NOT NULL CHECK (reason IN ('INASISTENCIA', 'COBERTURA_VOLUNTARIA', 'RECUPERACION_DEUDA', 'AJUSTE_MANUAL_ADMIN')),
          notes TEXT,
          created_at TEXT NOT NULL DEFAULT (datetime('now')),
          FOREIGN KEY (neighbor_id) REFERENCES neighbors(id) ON DELETE RESTRICT,
          FOREIGN KEY (scheduled_shift_id) REFERENCES scheduled_shifts(id) ON DELETE SET NULL
        )
      ''');

      // Triggers to automatically synchronize neighbors.balance with balance_ledger_records
      await _ensureLedgerTriggers(db);

      // 8. Manual planning change log
      await _createChangeLog(db);

      // 9. Calendar exceptions (no-patrol nights)
      await _createExceptions(db);

      // Indexes
      await _ensureIndexes(db);

      AppLogger.create('DATABASE', 'Schema creation completed successfully');
    } catch (e) {
      AppLogger.error('DATABASE', 'Table creation failed', e);
      rethrow;
    }
  }

  Future _createChangeLog(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS schedule_change_log (
        id TEXT PRIMARY KEY,
        action TEXT NOT NULL CHECK (action IN ('ADD', 'REMOVE', 'MOVE', 'SWAP', 'REPLACE', 'REOPEN_AUDIT', 'DELETE_SHIFT')),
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
        target_shift_template_name TEXT,
        shift_snapshot_id TEXT,
        target_shift_snapshot_id TEXT,
        FOREIGN KEY (shift_id) REFERENCES scheduled_shifts(id) ON DELETE SET NULL,
        FOREIGN KEY (neighbor_id) REFERENCES neighbors(id) ON DELETE SET NULL,
        FOREIGN KEY (target_shift_id) REFERENCES scheduled_shifts(id) ON DELETE SET NULL,
        FOREIGN KEY (target_neighbor_id) REFERENCES neighbors(id) ON DELETE SET NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_change_log_shift ON schedule_change_log(shift_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_change_log_created ON schedule_change_log(created_at)',
    );
  }

  Future _createExceptions(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS schedule_exceptions (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        shift_template_id TEXT,
        reason TEXT,
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        FOREIGN KEY (shift_template_id) REFERENCES shift_templates(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_exceptions_date ON schedule_exceptions(date)',
    );
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_exceptions_unique
      ON schedule_exceptions(date, COALESCE(shift_template_id, '*'))
    ''');
  }

  Future close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
      AppLogger.info('DATABASE', 'Connection closed');
    }
  }
}
