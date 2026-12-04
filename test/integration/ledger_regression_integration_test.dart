import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/data/repositories/neighbor_repository_impl.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';

import '../support/db_harness.dart';
import '../support/shift_fixtures.dart';

void main() {
  setUpAll(DbHarness.initFfi);

  late AppDatabase appDatabase;
  late Database db;
  late NeighborRepositoryImpl repository;

  setUp(() async {
    await DbHarness.reset();
    appDatabase = AppDatabase.instance;
    db = await appDatabase.database;
    repository = NeighborRepositoryImpl(appDatabase: appDatabase);
    await insertNeighbor(db, 'n1', name: 'Neighbor One');
    await insertNeighbor(db, 'n2', name: 'Neighbor Two');
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertShift(db, 'shift-a', '2026-11-10', 'tpl-1');
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test(
    'editing a neighbor never overwrites the trigger-owned balance',
    () async {
      await db.insert('balance_ledger_records', {
        'id': 'ledger-1',
        'neighbor_id': 'n1',
        'scheduled_shift_id': null,
        'delta': -1,
        'reason': 'AJUSTE_MANUAL_ADMIN',
      });
      expect(await _balance(db, 'n1'), -1);

      final stale = NeighborEntity(
        id: 'n1',
        fullName: 'Neighbor One Edited',
        gender: Gender.male,
        operationalProfile: OperationalProfile.active,
        balance: 0,
        isActive: true,
      );
      final result = await repository.updateNeighbor(stale);

      expect(result.isRight(), true);
      expect(await _balance(db, 'n1'), -1);
      final row = await db.query(
        'neighbors',
        where: 'id = ?',
        whereArgs: ['n1'],
      );
      expect(row.single['full_name'], 'Neighbor One Edited');
    },
  );

  test('moving a ledger row between neighbors adjusts both balances', () async {
    await db.insert('balance_ledger_records', {
      'id': 'ledger-move',
      'neighbor_id': 'n1',
      'scheduled_shift_id': null,
      'delta': -2,
      'reason': 'AJUSTE_MANUAL_ADMIN',
    });
    expect(await _balance(db, 'n1'), -2);
    expect(await _balance(db, 'n2'), 0);

    await db.update(
      'balance_ledger_records',
      {'neighbor_id': 'n2'},
      where: 'id = ?',
      whereArgs: ['ledger-move'],
    );

    expect(await _balance(db, 'n1'), 0);
    expect(await _balance(db, 'n2'), -2);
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
