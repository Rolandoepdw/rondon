import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:rondon/features/neighbors/domain/entities/base_squad.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/neighbors/domain/repositories/base_squad_repository.dart';
import 'package:rondon/features/neighbors/domain/repositories/neighbor_repository.dart';
import 'package:rondon/features/settings/domain/repositories/settings_repository.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_repository.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_template_repository.dart';
import 'package:rondon/features/shifts/domain/usecases/generate_cycle_schedule.dart';

class MockNeighborRepository extends Mock implements INeighborRepository {}

class MockBaseSquadRepository extends Mock implements IBaseSquadRepository {}

class MockShiftTemplateRepository extends Mock
    implements IShiftTemplateRepository {}

class MockShiftRepository extends Mock implements IShiftRepository {}

class MockSettingsRepository extends Mock implements ISettingsRepository {}

void main() {
  late GenerateCycleSchedule usecase;
  late MockNeighborRepository mockNeighborRepository;
  late MockBaseSquadRepository mockBaseSquadRepository;
  late MockShiftTemplateRepository mockShiftTemplateRepository;
  late MockShiftRepository mockShiftRepository;
  late MockSettingsRepository mockSettingsRepository;

  setUp(() {
    mockNeighborRepository = MockNeighborRepository();
    mockBaseSquadRepository = MockBaseSquadRepository();
    mockShiftTemplateRepository = MockShiftTemplateRepository();
    mockShiftRepository = MockShiftRepository();
    mockSettingsRepository = MockSettingsRepository();

    usecase = GenerateCycleSchedule(
      neighborRepository: mockNeighborRepository,
      squadRepository: mockBaseSquadRepository,
      templateRepository: mockShiftTemplateRepository,
      shiftRepository: mockShiftRepository,
      settingsRepository: mockSettingsRepository,
    );

    when(() => mockSettingsRepository.getMinDaysBetweenShifts())
        .thenAnswer((_) async => const Right(3));
    when(() => mockShiftRepository.getShiftsByDateRange(any(), any()))
        .thenAnswer((_) async => const Right([]));
    when(() => mockShiftRepository.saveGeneratedShifts(any()))
        .thenAnswer((_) async => const Right(null));

    registerFallbackValue(<ScheduledShiftEntity>[]);
    registerFallbackValue(DateTime(2000));
  });

  final t1 = ShiftTemplateEntity(
    id: 't1',
    name: 'Turno 1',
    startTime: '22:00',
    endTime: '02:00',
    allowedGender: AllowedGenderPolicy.mixed,
    targetQuota: 2,
    minActiveProfiles: 1,
    displayOrder: 1,
    isActive: true,
  );

  final n1 = NeighborEntity(
    id: 'n1',
    fullName: 'Active Neighbor',
    gender: Gender.male,
    operationalProfile: OperationalProfile.active,
    balance: 0,
    isActive: true,
  );

  final n2 = NeighborEntity(
    id: 'n2',
    fullName: 'Support Neighbor',
    gender: Gender.female,
    operationalProfile: OperationalProfile.support,
    balance: 0,
    isActive: true,
  );

  void arrange({
    List<ShiftTemplateEntity>? templates,
    List<BaseSquadEntity> squads = const [],
    List<NeighborEntity>? neighbors,
    List<ScheduledShiftEntity> existing = const [],
  }) {
    when(() => mockShiftTemplateRepository.getActiveTemplates())
        .thenAnswer((_) async => Right(templates ?? [t1]));
    when(() => mockBaseSquadRepository.getAllSquads())
        .thenAnswer((_) async => Right(squads));
    when(
      () => mockNeighborRepository.getAllNeighbors(
        onlyActive: any(named: 'onlyActive'),
      ),
    ).thenAnswer((_) async => Right(neighbors ?? [n1, n2]));
    when(() => mockShiftRepository.getShiftsByDateRange(any(), any()))
        .thenAnswer((_) async => Right(existing));
  }

  test('generates shifts and saves them', () async {
    arrange();

    final result = await usecase(
      GenerateParams(
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 10, 1),
      ),
    );

    expect(result, const Right(null));
    verify(() => mockShiftRepository.saveGeneratedShifts(any())).called(1);
  });

  test('respects the rest period from planned but unaudited shifts', () async {
    final previousShift = ScheduledShiftEntity(
      id: 'previous',
      date: DateTime(2026, 9, 29),
      shiftTemplateId: t1.id,
      template: t1,
      status: ShiftStatus.planificado,
      assignments: [
        ShiftAssignmentEntity(
          id: 'a-previous',
          scheduledShiftId: 'previous',
          neighborId: n1.id,
          neighbor: n1,
          isSubstitute: false,
          attendanceStatus: AttendanceStatus.pendiente,
          effectiveOperationalProfile: OperationalProfile.active,
          balanceImpacted: false,
        ),
      ],
    );
    arrange(neighbors: [n1], existing: [previousShift]);

    await usecase(
      GenerateParams(
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 10, 1),
      ),
    );

    final captured =
        verify(() => mockShiftRepository.saveGeneratedShifts(captureAny()))
                .captured
                .first
            as List<ScheduledShiftEntity>;
    expect(captured.single.assignments, isEmpty);
  });

  test('prioritizes neighbors with debt (fair share)', () async {
    final debtor = NeighborEntity(
      id: 'n_debt',
      fullName: 'Debtor',
      gender: Gender.male,
      operationalProfile: OperationalProfile.active,
      balance: -2,
      isActive: true,
    );
    final neutral = NeighborEntity(
      id: 'n_neutral',
      fullName: 'Neutral',
      gender: Gender.male,
      operationalProfile: OperationalProfile.active,
      balance: 0,
      isActive: true,
    );
    arrange(neighbors: [neutral, debtor]);

    await usecase(
      GenerateParams(
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 10, 1),
      ),
    );

    final captured =
        verify(() => mockShiftRepository.saveGeneratedShifts(captureAny()))
                .captured
                .first
            as List<ScheduledShiftEntity>;
    final assignedIds = captured.single.assignments
        .map((a) => a.neighborId)
        .toList();
    expect(assignedIds.first, 'n_debt');
  });

  test('ensures the minimum number of active profiles', () async {
    final securityTemplate = ShiftTemplateEntity(
      id: 'secure',
      name: 'Secure Turn',
      startTime: '22:00',
      endTime: '02:00',
      allowedGender: AllowedGenderPolicy.mixed,
      targetQuota: 2,
      minActiveProfiles: 1,
      displayOrder: 1,
      isActive: true,
    );
    final support = NeighborEntity(
      id: 'support',
      fullName: 'A Support',
      gender: Gender.male,
      operationalProfile: OperationalProfile.support,
      balance: -5,
      isActive: true,
    );
    final active = NeighborEntity(
      id: 'active',
      fullName: 'B Active',
      gender: Gender.male,
      operationalProfile: OperationalProfile.active,
      balance: 0,
      isActive: true,
    );
    arrange(templates: [securityTemplate], neighbors: [support, active]);

    await usecase(
      GenerateParams(
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 10, 1),
      ),
    );

    final captured =
        verify(() => mockShiftRepository.saveGeneratedShifts(captureAny()))
                .captured
                .first
            as List<ScheduledShiftEntity>;
    expect(captured.single.activeProfilesCount, greaterThanOrEqualTo(1));
  });

  test(
    'never assigns someone twice on the same day across templates',
    () async {
      final evening = ShiftTemplateEntity(
        id: 'evening',
        name: 'Evening',
        startTime: '20:00',
        endTime: '23:00',
        allowedGender: AllowedGenderPolicy.mixed,
        targetQuota: 1,
        minActiveProfiles: 1,
        displayOrder: 1,
        isActive: true,
      );
      final dawn = ShiftTemplateEntity(
        id: 'dawn',
        name: 'Dawn',
        startTime: '00:00',
        endTime: '04:00',
        allowedGender: AllowedGenderPolicy.mixed,
        targetQuota: 1,
        minActiveProfiles: 1,
        displayOrder: 2,
        isActive: true,
      );
      final onlyNeighbor = NeighborEntity(
        id: 'only',
        fullName: 'Only Neighbor',
        gender: Gender.male,
        operationalProfile: OperationalProfile.active,
        balance: 0,
        isActive: true,
      );
      arrange(templates: [evening, dawn], neighbors: [onlyNeighbor]);
      when(() => mockSettingsRepository.getMinDaysBetweenShifts())
          .thenAnswer((_) async => const Right(0));

      await usecase(
        GenerateParams(
          startDate: DateTime(2026, 10, 1),
          endDate: DateTime(2026, 10, 1),
        ),
      );

      final captured =
          verify(() => mockShiftRepository.saveGeneratedShifts(captureAny()))
                  .captured
                  .first
              as List<ScheduledShiftEntity>;
      final assignedTwice = captured.any(
        (shift) => shift.assignments.length > 1,
      );
      expect(assignedTwice, false);
    },
  );

  test('rotates squads for the same template over multiple days', () async {
    final s1 = BaseSquadEntity(id: 's1', name: 'Squad 1', members: [n1]);
    final s2 = BaseSquadEntity(id: 's2', name: 'Squad 2', members: [n2]);
    when(() => mockSettingsRepository.getMinDaysBetweenShifts())
        .thenAnswer((_) async => const Right(0));
    arrange(squads: [s1, s2], neighbors: [n1, n2]);

    await usecase(
      GenerateParams(
        startDate: DateTime(2026, 10, 1),
        endDate: DateTime(2026, 10, 2),
      ),
    );

    final captured =
        verify(() => mockShiftRepository.saveGeneratedShifts(captureAny()))
                .captured
                .first
            as List<ScheduledShiftEntity>;
    expect(captured.length, 2);
    expect(captured[0].assignments.first.neighborId, 'n1');
    expect(captured[1].assignments.first.neighborId, 'n2');
  });
}
