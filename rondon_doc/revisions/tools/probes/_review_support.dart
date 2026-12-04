// ignore_for_file: avoid_print
//
// Soporte compartido por las sondas de revisión.
//
// IMPORTANTE: este harness usa el mismo AppDatabase que la app. No debe
// ejecutarse contra la base de datos real. `tools/run_review.ps1` copia el
// proyecto a una carpeta temporal y ejecuta ahí, de modo que la base de datos
// de la app nunca se toca. Como segunda barrera, `reset()` exige la variable
// de entorno RONDON_REVIEW_ALLOW_DB=1; así una ejecución accidental en el repo
// se detiene antes de borrar nada.
import 'dart:io';

import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';

class ReviewHarness {
  static void initFfi() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  /// Borra la base de datos local y aborta si el archivo sigue bloqueado.
  static Future<void> reset() async {
    if (Platform.environment['RONDON_REVIEW_ALLOW_DB'] != '1') {
      throw StateError(
        'Las sondas de revisión borran la base de datos. Ejecuta '
        'tools/run_review.ps1 (trabaja sobre una copia temporal) o define '
        'RONDON_REVIEW_ALLOW_DB=1 solo si sabes que estás en una copia.',
      );
    }
    final appDatabase = AppDatabase.instance;
    await appDatabase.close();
    final path = join(await getDatabasesPath(), 'rondon.db');
    await deleteDatabase(path);
    if (await databaseExists(path)) {
      throw StateError(
        'No se pudo borrar "$path". Lo más probable es que la app Rondón '
        'esté abierta y tenga la base de datos bloqueada. Cierra la app o '
        'ejecuta tools/run_review.ps1, que trabaja sobre una copia temporal.',
      );
    }
  }

  static Future<void> close() => AppDatabase.instance.close();
}

Future<void> insertTemplate(
  Database db,
  String id, {
  int quota = 1,
  int minActive = 1,
  String policy = 'MIXED',
}) async {
  await db.insert('shift_templates', {
    'id': id,
    'name': 'Turno $id',
    'start_time': '20:00',
    'end_time': '00:00',
    'allowed_gender': policy,
    'target_quota': quota,
    'min_active_profiles': minActive,
    'display_order': 1,
    'is_active': 1,
  });
}

Future<void> insertNeighbor(
  Database db,
  String id, {
  required String name,
  String gender = 'MALE',
  String profile = 'ACTIVE',
  bool active = true,
  int balance = 0,
}) async {
  await db.insert('neighbors', {
    'id': id,
    'full_name': name,
    'gender': gender,
    'operational_profile': profile,
    'balance': balance,
    'is_active': active ? 1 : 0,
  });
}

Future<void> insertShift(
  Database db,
  String id,
  String date,
  String templateId, {
  String status = 'PLANIFICADO',
}) async {
  await db.insert('scheduled_shifts', {
    'id': id,
    'date': date,
    'shift_template_id': templateId,
    'status': status,
  });
}

Future<void> insertAssignment(
  Database db,
  String id,
  String shiftId,
  String neighborId, {
  bool isSubstitute = false,
  String? substituteFor,
  String status = 'PENDIENTE',
  String profile = 'ACTIVE',
}) async {
  await db.insert('shift_assignments', {
    'id': id,
    'scheduled_shift_id': shiftId,
    'neighbor_id': neighborId,
    'is_substitute': isSubstitute ? 1 : 0,
    'substitute_for_neighbor_id': substituteFor,
    'attendance_status': status,
    'effective_operational_profile': profile,
    'balance_impacted': status == 'PENDIENTE' ? 0 : 1,
  });
}

Future<List<String>> assignedNeighborIds(Database db, String shiftId) async {
  final rows = await db.query(
    'shift_assignments',
    columns: ['neighbor_id'],
    where: 'scheduled_shift_id = ?',
    whereArgs: [shiftId],
    orderBy: 'neighbor_id',
  );
  return rows.map((row) => row['neighbor_id'] as String).toList();
}

Future<int> ledgerCount(Database db) async {
  final rows = await db.rawQuery(
    'SELECT COUNT(*) AS count FROM balance_ledger_records',
  );
  return rows.single['count'] as int;
}
