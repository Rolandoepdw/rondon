import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/data/repositories/base_squad_repository_impl.dart';
import 'package:rondon/features/neighbors/data/repositories/neighbor_repository_impl.dart';
import 'package:rondon/features/neighbors/domain/entities/base_squad.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/shifts/data/repositories/shift_template_repository_impl.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase appDatabase;
  late BaseSquadRepositoryImpl squadRepository;
  late NeighborRepositoryImpl neighborRepository;
  late ShiftTemplateRepositoryImpl templateRepository;

  setUp(() async {
    appDatabase = AppDatabase.instance;
    await appDatabase.close();
    final dbPath = await getDatabasesPath();
    await deleteDatabase(join(dbPath, 'rondon.db'));
    await DatabaseSeeder.seedDatabase();
    squadRepository = BaseSquadRepositoryImpl(appDatabase: appDatabase);
    neighborRepository = NeighborRepositoryImpl(appDatabase: appDatabase);
    templateRepository = ShiftTemplateRepositoryImpl(appDatabase: appDatabase);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('editing a squad adds and removes members', () async {
    final neighbors = (await neighborRepository.getAllNeighbors(
      onlyActive: false,
    )).getOrElse(() => <NeighborEntity>[]);
    final candidateOne = neighbors.firstWhere(
      (neighbor) => neighbor.baseSquadId == null,
    );
    final candidateTwo = neighbors.lastWhere(
      (neighbor) => neighbor.baseSquadId == null,
    );

    final squad = BaseSquadEntity(
      id: 'squad-edit-test',
      name: 'Cuadrilla de prueba',
      members: [candidateOne, candidateTwo],
    );
    expect((await squadRepository.createSquad(squad)).isRight(), true);

    var stored = (await squadRepository.getSquadById(squad.id))
        .getOrElse(() => null)!;
    expect(stored.members.map((member) => member.id).toSet(), {
      candidateOne.id,
      candidateTwo.id,
    });

    final edited = BaseSquadEntity(
      id: squad.id,
      name: 'Cuadrilla editada',
      members: [candidateOne],
    );
    expect((await squadRepository.updateSquad(edited)).isRight(), true);

    stored = (await squadRepository.getSquadById(squad.id))
        .getOrElse(() => null)!;
    expect(stored.name, 'Cuadrilla editada');
    expect(stored.members.map((member) => member.id), [candidateOne.id]);

    final freed = (await neighborRepository.getNeighborById(candidateTwo.id))
        .getOrElse(() => null)!;
    expect(freed.baseSquadId, isNull);
  });

  test('inactive templates stay visible for the administrator but not for the planner', () async {
    final allBefore = (await templateRepository.getAllTemplates()).getOrElse(
      () => throw StateError('No templates'),
    );
    final first = allBefore.first;

    expect((await templateRepository.deleteTemplate(first.id)).isRight(), true);

    final allAfter = (await templateRepository.getAllTemplates()).getOrElse(
      () => throw StateError('No templates'),
    );
    final activeAfter = (await templateRepository.getActiveTemplates())
        .getOrElse(() => throw StateError('No active templates'));

    expect(allAfter.length, allBefore.length);
    expect(
      allAfter.firstWhere((template) => template.id == first.id).isActive,
      false,
    );
    expect(activeAfter.any((template) => template.id == first.id), false);
  });
}
