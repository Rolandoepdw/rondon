import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/services/backup_service.dart';
import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/data/repositories/base_squad_repository_impl.dart';
import 'package:rondon/features/neighbors/data/repositories/neighbor_repository_impl.dart';
import 'package:rondon/features/settings/data/repositories/settings_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/schedule_exception_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/shift_template_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_exception.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/shifts/domain/usecases/generate_cycle_schedule.dart';

import '../support/db_harness.dart';
import '../support/shift_fixtures.dart';

void main() {
  setUpAll(DbHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late ShiftRepositoryImpl shifts;
  late DateTime fakeNow;

  setUp(() async {
    await DbHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    fakeNow = DateTime(2026, 11, 11, 5);
    shifts = ShiftRepositoryImpl(appDatabase: appDatabase, now: () => fakeNow);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test(
    'shift keeps the template snapshot after the template changes',
    () async {
      await insertTemplate(db, 'tpl-1', quota: 2);
      final template = ShiftTemplateEntity(
        id: 'tpl-1',
        name: 'Turno tpl-1',
        startTime: '20:00',
        endTime: '00:00',
        allowedGender: AllowedGenderPolicy.mixed,
        targetQuota: 2,
        minActiveProfiles: 1,
        displayOrder: 1,
        isActive: true,
      );
      await shifts.saveGeneratedShifts([
        ScheduledShiftEntity(
          id: 's1',
          date: DateTime(2026, 11, 20),
          shiftTemplateId: 'tpl-1',
          template: template,
          status: ShiftStatus.planificado,
        ),
      ]);

      await db.update(
        'shift_templates',
        {'name': 'Nombre nuevo', 'target_quota': 9},
        where: 'id = ?',
        whereArgs: ['tpl-1'],
      );

      final loaded = (await shifts.getShiftById('s1'))
          .getOrElse(() => throw StateError('failure'))!;
      expect(loaded.template!.name, 'Turno tpl-1');
      expect(loaded.template!.targetQuota, 2);
    },
  );

  test(
    'reopening an audit reverses the ledger and allows re-auditing',
    () async {
      await insertTemplate(db, 'tpl-1', quota: 2);
      await insertNeighbor(db, 'n1', name: 'Neighbor One');
      await insertNeighbor(db, 'n2', name: 'Neighbor Two');
      await insertShift(db, 's1', '2026-11-10', 'tpl-1', status: 'AUDITADO');
      await insertAssignment(db, 'a1', 's1', 'n1', status: 'FALTA');
      await insertAssignment(db, 'a2', 's1', 'n2', status: 'PRESENTE');
      await db.insert('balance_ledger_records', {
        'id': 'ledger-1',
        'neighbor_id': 'n1',
        'scheduled_shift_id': 's1',
        'delta': -1,
        'reason': 'INASISTENCIA',
      });

      final reopened = await shifts.reopenShiftAudit(
        shiftId: 's1',
        reason: 'Se registró mal la asistencia',
      );

      expect(reopened.isRight(), true);
      expect(await _balance(db, 'n1'), 0);
      final shift = (await shifts.getShiftById('s1'))
          .getOrElse(() => throw StateError('failure'))!;
      expect(shift.status, isNot(ShiftStatus.auditado));
      expect(
        shift.assignments.every(
          (assignment) =>
              assignment.attendanceStatus == AttendanceStatus.pendiente &&
              !assignment.balanceImpacted,
        ),
        true,
      );
      final log = await db.query(
        'schedule_change_log',
        where: 'action = ?',
        whereArgs: ['REOPEN_AUDIT'],
      );
      expect(log.single['reason'], 'Se registró mal la asistencia');

      final audited = await shifts.auditShiftAttendance(
        shiftId: 's1',
        attendanceMap: {
          'n1': AttendanceStatus.presente,
          'n2': AttendanceStatus.presente,
        },
      );
      expect(audited.isRight(), true);
      expect(await _balance(db, 'n1'), 0);
      final after = (await shifts.getShiftById('s1'))
          .getOrElse(() => throw StateError('failure'))!;
      expect(after.status, ShiftStatus.auditado);
    },
  );

  test('reopening an audit requires a reason and an audited shift', () async {
    await insertTemplate(db, 'tpl-1');
    await insertShift(db, 's1', '2026-11-10', 'tpl-1');

    final noReason = await shifts.reopenShiftAudit(shiftId: 's1', reason: ' ');
    expect(noReason.isLeft(), true);

    final notAudited = await shifts.reopenShiftAudit(
      shiftId: 's1',
      reason: 'Motivo',
    );
    expect(notAudited.isLeft(), true);
  });

  test('deleting a shift is blocked by audit or ledger history', () async {
    await insertTemplate(db, 'tpl-1');
    await insertNeighbor(db, 'n1', name: 'Neighbor One');
    await insertShift(db, 'planned', '2026-11-20', 'tpl-1');
    await insertAssignment(db, 'a1', 'planned', 'n1');

    expect((await shifts.deleteShift('planned')).isRight(), true);
    final assignments = await db.query(
      'shift_assignments',
      where: 'scheduled_shift_id = ?',
      whereArgs: ['planned'],
    );
    expect(assignments, isEmpty);

    await insertShift(db, 'audited', '2026-11-19', 'tpl-1', status: 'AUDITADO');
    expect((await shifts.deleteShift('audited')).isLeft(), true);

    await insertShift(db, 'with-ledger', '2026-11-21', 'tpl-1');
    await db.insert('balance_ledger_records', {
      'id': 'ledger-1',
      'neighbor_id': 'n1',
      'scheduled_shift_id': 'with-ledger',
      'delta': 1,
      'reason': 'COBERTURA_VOLUNTARIA',
    });
    expect((await shifts.deleteShift('with-ledger')).isLeft(), true);
    final stillThere = await db.query(
      'scheduled_shifts',
      where: 'id = ?',
      whereArgs: ['with-ledger'],
    );
    expect(stillThere, isNotEmpty);
  });

  test(
    'change log can be filtered by shift, neighbor, action, dates and text',
    () async {
      await insertTemplate(db, 'tpl-1');
      await insertNeighbor(db, 'n1', name: 'Ana Uno');
      await insertNeighbor(db, 'n2', name: 'Luis Dos');
      await insertShift(db, 's1', '2026-11-10', 'tpl-1');
      await insertShift(db, 's2', '2026-11-12', 'tpl-1');
      await db.insert('schedule_change_log', {
        'id': 'log-1',
        'action': 'ADD',
        'shift_id': 's1',
        'neighbor_id': 'n1',
        'reason': 'Cobertura de urgencia',
        'created_at': '2026-11-01 10:00:00',
      });
      await db.insert('schedule_change_log', {
        'id': 'log-2',
        'action': 'MOVE',
        'shift_id': 's2',
        'neighbor_id': 'n2',
        'target_shift_id': 's1',
        'reason': 'Cambio de fecha',
        'created_at': '2026-11-05 10:00:00',
      });

      expect(
        (await shifts.getChangeLog(shiftId: 's1')).getOrElse(() => []).length,
        2,
      );
      expect(
        (await shifts.getChangeLog(neighborId: 'n2'))
            .getOrElse(() => [])
            .length,
        1,
      );
      expect(
        (await shifts.getChangeLog(action: 'MOVE')).getOrElse(() => []).length,
        1,
      );
      expect(
        (await shifts.getChangeLog(
          from: DateTime(2026, 11, 4),
          to: DateTime(2026, 11, 6),
        )).getOrElse(() => []).length,
        1,
      );
      final byText = (await shifts.getChangeLog(search: 'Ana'))
          .getOrElse(() => []);
      expect(byText.single.id, 'log-1');
    },
  );

  test(
    'calendar exceptions keep the planner from creating that night',
    () async {
      await insertTemplate(db, 'tpl-1');
      await insertNeighbor(db, 'n1', name: 'Neighbor One');
      final exceptions = ScheduleExceptionRepositoryImpl(
        appDatabase: appDatabase,
        now: () => fakeNow,
      );
      final result = await exceptions.addException(
        ScheduleExceptionEntity(
          id: 'exc-1',
          date: DateTime(2026, 11, 20),
          reason: 'Fiesta del barrio',
          createdAt: DateTime(2026, 11, 1),
        ),
      );
      expect(result.isRight(), true);

      final usecase = GenerateCycleSchedule(
        neighborRepository: NeighborRepositoryImpl(appDatabase: appDatabase),
        squadRepository: BaseSquadRepositoryImpl(appDatabase: appDatabase),
        templateRepository: ShiftTemplateRepositoryImpl(
          appDatabase: appDatabase,
        ),
        shiftRepository: shifts,
        settingsRepository: SettingsRepositoryImpl(appDatabase: appDatabase),
        exceptionRepository: exceptions,
      );

      final generated = await usecase(
        GenerateParams(
          startDate: DateTime(2026, 11, 20),
          endDate: DateTime(2026, 11, 21),
        ),
      );
      expect(generated.isRight(), true);

      final shiftsOnExcludedDay = await db.query(
        'scheduled_shifts',
        where: 'date = ?',
        whereArgs: ['2026-11-20'],
      );
      expect(shiftsOnExcludedDay, isEmpty);
      final generatedOnOtherDay = await db.query(
        'scheduled_shifts',
        where: 'date = ?',
        whereArgs: ['2026-11-21'],
      );
      expect(generatedOnOtherDay, isNotEmpty);
    },
  );

  test(
    'backup restores the complete database and can be applied twice',
    () async {
      await insertTemplate(db, 'tpl-1');
      await insertNeighbor(db, 'n1', name: 'Neighbor One');
      await insertShift(db, 's1', '2026-11-10', 'tpl-1');
      await insertAssignment(db, 'a1', 's1', 'n1', status: 'FALTA');
      await db.insert('balance_ledger_records', {
        'id': 'ledger-1',
        'neighbor_id': 'n1',
        'scheduled_shift_id': 's1',
        'delta': -1,
        'reason': 'INASISTENCIA',
      });

      final backup = BackupService(appDatabase: appDatabase);
      final created = await backup.createBackup();
      expect(created.isRight(), true);
      final path = created
          .getOrElse(() => throw StateError('backup failed'))
          .path;
      final payload =
          jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
      expect(payload['schemaVersion'], await db.getVersion());
      expect(payload['schemaVersion'], 9);

      await DatabaseSeeder.clearDatabase();
      expect(await db.query('neighbors'), isEmpty);
      expect(await db.query('scheduled_shifts'), isEmpty);

      expect((await backup.restoreBackup(path)).isRight(), true);
      expect((await db.query('neighbors')).length, 1);
      expect((await db.query('scheduled_shifts')).length, 1);
      expect((await db.query('shift_assignments')).length, 1);
      expect(await _balance(db, 'n1'), -1);

      expect((await backup.restoreBackup(path)).isRight(), true);
      expect((await db.query('neighbors')).length, 1);
      expect(await _balance(db, 'n1'), -1);
    },
  );

  test('backup files never collide even at the same clock instant', () async {
    final fixedNow = DateTime(2026, 11, 10, 12);
    final backup = BackupService(appDatabase: appDatabase, now: () => fixedNow);
    final first = await backup.createBackup();
    final second = await backup.createBackup();

    final firstPath = first
        .getOrElse(() => throw StateError('first failed'))
        .path;
    final secondPath = second
        .getOrElse(() => throw StateError('second failed'))
        .path;
    expect(firstPath, isNot(secondPath));
    expect(await File(firstPath).exists(), true);
    expect(await File(secondPath).exists(), true);
  });

  test(
    'backup from a newer schema is rejected without touching data',
    () async {
      await insertTemplate(db, 'tpl-1');
      await insertNeighbor(db, 'n1', name: 'Original');

      final backup = BackupService(appDatabase: appDatabase);
      final created = await backup.createBackup();
      final original = created.getOrElse(
        () => throw StateError('backup failed'),
      );
      final payload = jsonDecode(
        await File(original.path).readAsString(),
      ) as Map<String, dynamic>;
      payload['schemaVersion'] = 10;
      final futurePath =
          '${Directory.systemTemp.path}${Platform.pathSeparator}'
          'rondon-future-${DateTime.now().microsecondsSinceEpoch}.json';
      await File(futurePath).writeAsString(jsonEncode(payload));

      await db.update(
        'neighbors',
        {'full_name': 'Cambiado antes de restaurar'},
        where: 'id = ?',
        whereArgs: ['n1'],
      );
      final restored = await backup.restoreBackup(futurePath);
      expect(restored.isLeft(), true);
      final row = await db.query(
        'neighbors',
        columns: ['full_name'],
        where: 'id = ?',
        whereArgs: ['n1'],
      );
      expect(row.single['full_name'], 'Cambiado antes de restaurar');
      await File(futurePath).delete();
    },
  );

  test('backup can be exported to a chosen file and imported back', () async {
    await insertTemplate(db, 'tpl-1');
    await insertNeighbor(db, 'n1', name: 'Neighbor One');
    await insertShift(db, 's1', '2026-11-10', 'tpl-1');

    final backup = BackupService(appDatabase: appDatabase);
    final exportPath =
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'rondon-export-${DateTime.now().microsecondsSinceEpoch}.json';
    final exported = await backup.exportToFile(exportPath);
    expect(exported.isRight(), true);
    expect(File(exportPath).existsSync(), true);

    await DatabaseSeeder.clearDatabase();
    expect(await db.query('neighbors'), isEmpty);

    expect((await backup.restoreBackup(exportPath)).isRight(), true);
    expect((await db.query('neighbors')).length, 1);
    await File(exportPath).delete();
  });

  test(
    'old backup without notification keys gets defaults on restore',
    () async {
      await insertTemplate(db, 'tpl-1');
      await insertNeighbor(db, 'n1', name: 'Neighbor One');

      final backup = BackupService(appDatabase: appDatabase);
      final created = await backup.createBackup();
      final original = created.getOrElse(
        () => throw StateError('backup failed'),
      );
      final payload = jsonDecode(
        await File(original.path).readAsString(),
      ) as Map<String, dynamic>;
      payload['schemaVersion'] = 8;
      final tables = payload['tables'] as Map<String, dynamic>;
      final settings = tables['app_settings'] as List<dynamic>;
      settings.removeWhere(
        (row) =>
            row is Map &&
            {
              'notifications_enabled',
              'reminder_morning_enabled',
              'reminder_evening_enabled',
            }.contains(row['key']),
      );
      final legacyPath =
          '${Directory.systemTemp.path}${Platform.pathSeparator}'
          'rondon-legacy-${DateTime.now().microsecondsSinceEpoch}.json';
      await File(legacyPath).writeAsString(jsonEncode(payload));

      await DatabaseSeeder.clearDatabase();
      expect((await backup.restoreBackup(legacyPath)).isRight(), true);

      final restoredSettings = await db.query(
        'app_settings',
        where: 'key IN (?, ?, ?)',
        whereArgs: [
          'notifications_enabled',
          'reminder_morning_enabled',
          'reminder_evening_enabled',
        ],
      );
      expect(restoredSettings.length, 3);
      expect(restoredSettings.every((row) => row['value'] == '1'), true);

      final settingsRepo = SettingsRepositoryImpl(appDatabase: appDatabase);
      expect(
        (await settingsRepo.setNotificationsEnabled(false)).isRight(),
        true,
      );
      expect(
        (await settingsRepo.getNotificationsEnabled()).getOrElse(() => true),
        false,
      );
      await File(legacyPath).delete();
    },
  );

  test('minimum rest setting never accepts zero', () async {
    final settings = SettingsRepositoryImpl(appDatabase: appDatabase);

    expect((await settings.setMinDaysBetweenShifts(0)).isLeft(), true);
    expect((await settings.setMinDaysBetweenShifts(-1)).isLeft(), true);
    expect((await settings.getMinDaysBetweenShifts()).getOrElse(() => 0), 3);

    await db.update(
      'app_settings',
      {'value': '0'},
      where: 'key = ?',
      whereArgs: ['min_days_between_shifts'],
    );
    expect((await settings.getMinDaysBetweenShifts()).getOrElse(() => 0), 1);

    expect((await settings.setMinDaysBetweenShifts(2)).isRight(), true);
    expect((await settings.getMinDaysBetweenShifts()).getOrElse(() => 0), 2);
  });

  test('neighbors can be deactivated without losing their history', () async {
    await insertNeighbor(db, 'n1', name: 'Neighbor One');

    final neighbors = NeighborRepositoryImpl(appDatabase: appDatabase);
    expect((await neighbors.setNeighborActive('n1', false)).isRight(), true);
    final active = await neighbors.getAllNeighbors(onlyActive: true);
    expect(active.getOrElse(() => []), isEmpty);
    final all = await neighbors.getAllNeighbors(onlyActive: false);
    expect(all.getOrElse(() => []).single.isActive, false);

    expect((await neighbors.setNeighborActive('n1', true)).isRight(), true);
    final reactivated = await neighbors.getAllNeighbors(onlyActive: true);
    expect(reactivated.getOrElse(() => []).single.isActive, true);
  });
}

Future<int> _balance(Database db, String neighborId) async {
  final rows = await db.query(
    'neighbors',
    columns: ['balance'],
    where: 'id = ?',
    whereArgs: [neighborId],
  );
  return rows.single['balance'] as int;
}
