import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/core/utils/seed_scenario.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/data/repositories/base_squad_repository_impl.dart';
import 'package:rondon/features/neighbors/data/repositories/neighbor_repository_impl.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/settings/data/repositories/settings_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/data/repositories/shift_template_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/shifts/domain/usecases/generate_cycle_schedule.dart';

/// Guards the promises the scheduling engine makes to the community:
/// nobody is overworked, nobody is forgotten, and nobody breaks a shift rule.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase appDatabase;
  late GenerateCycleSchedule generateSchedule;
  late ShiftRepositoryImpl shiftRepository;

  setUp(() async {
    final dbPath = await getDatabasesPath();
    await deleteDatabase(join(dbPath, 'rondon.db'));
    appDatabase = AppDatabase.instance;
    await appDatabase.close();

    shiftRepository = ShiftRepositoryImpl(appDatabase: appDatabase);
    generateSchedule = GenerateCycleSchedule(
      neighborRepository: NeighborRepositoryImpl(appDatabase: appDatabase),
      squadRepository: BaseSquadRepositoryImpl(appDatabase: appDatabase),
      templateRepository: ShiftTemplateRepositoryImpl(appDatabase: appDatabase),
      shiftRepository: shiftRepository,
      settingsRepository: SettingsRepositoryImpl(appDatabase: appDatabase),
    );
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test(
    'generated schedule respects quota, roster, rest and gender rules',
    () async {
      await DatabaseSeeder.load(
        SeedScenario.demoFull,
        anchor: DateTime(2026, 1, 1),
      );

      final start = DateTime(2026, 2, 2);
      final end = DateTime(2026, 2, 11);
      final result = await generateSchedule(
        GenerateParams(startDate: start, endDate: end),
      );
      expect(result.isRight(), true, reason: 'Generation must succeed');

      final shifts = _unwrap(
        await shiftRepository.getShiftsByDateRange(start, end),
      );
      expect(shifts, isNotEmpty);

      final templates = <String, ShiftTemplateEntity>{
        for (final shift in shifts) shift.template!.id: shift.template!,
      };
      final neighbors = <String, NeighborEntity>{
        for (final neighbor in _unwrap(
          await NeighborRepositoryImpl(appDatabase: appDatabase)
              .getAllNeighbors(onlyActive: false),
        ))
          neighbor.id: neighbor,
      };

      final assignedDates = <String, List<DateTime>>{};

      for (final shift in shifts) {
        final template = templates[shift.shiftTemplateId]!;

        expect(
          shift.assignments.length,
          lessThanOrEqualTo(template.targetQuota),
          reason: '${template.name} on ${shift.date} is over quota',
        );
        if (shift.status != ShiftStatus.deficitOperativo) {
          expect(
            shift.activeProfilesCount,
            greaterThanOrEqualTo(template.minActiveProfiles),
            reason: '${template.name} on ${shift.date} has no active cover',
          );
        }

        for (final assignment in shift.assignments) {
          final neighbor = neighbors[assignment.neighborId]!;
          expect(
            neighbor.isActive,
            true,
            reason: '${neighbor.fullName} is inactive but scheduled',
          );

          if (template.allowedGender == AllowedGenderPolicy.femaleOnly) {
            expect(
              neighbor.gender,
              Gender.female,
              reason: '${neighbor.fullName} is in a women-only shift',
            );
          }
          if (template.allowedGender == AllowedGenderPolicy.maleOnly &&
              neighbor.gender == Gender.female) {
            expect(
              assignment.effectiveOperationalProfile,
              OperationalProfile.support,
              reason: 'A woman in a men-only shift must serve as support',
            );
          }

          assignedDates.putIfAbsent(neighbor.id, () => []).add(shift.date);
        }
      }

      for (final entry in assignedDates.entries) {
        final dates = entry.value.toSet().toList()..sort();
        for (var i = 1; i < dates.length; i++) {
          final gap = dates[i].difference(dates[i - 1]).inDays;
          expect(
            gap,
            greaterThan(3),
            reason: 'Neighbor ${entry.key} works again after only $gap days',
          );
        }
      }
    },
  );

  test('generating the same range twice does not duplicate shifts', () async {
    await DatabaseSeeder.load(
      SeedScenario.demoFull,
      anchor: DateTime(2026, 1, 1),
    );

    final start = DateTime(2026, 2, 2);
    final end = DateTime(2026, 2, 4);
    expect(
      (await generateSchedule(GenerateParams(startDate: start, endDate: end)))
          .isRight(),
      true,
    );
    expect(
      (await generateSchedule(GenerateParams(startDate: start, endDate: end)))
          .isRight(),
      true,
    );

    final shifts = _unwrap(
      await shiftRepository.getShiftsByDateRange(start, end),
    );
    final keys = shifts
        .map(
          (s) =>
              '${s.date.toIso8601String().split('T').first}|${s.shiftTemplateId}',
        )
        .toList();
    expect(
      keys.length,
      keys.toSet().length,
      reason: 'The same shift was generated twice',
    );
  });
}

T _unwrap<T>(Either<dynamic, T> result) {
  return result.fold(
    (failure) => throw StateError('${failure.message}'),
    (value) => value,
  );
}
