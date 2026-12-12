// ignore_for_file: avoid_print
import 'dart:io';

import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';

/// Harness self-contained for this audit. It always uses a fresh temporary
/// directory, so it never touches the real app database.
class AuditHarness {
  static Directory? _directory;

  static void initFfi() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  static Future<void> reset() async {
    await AppDatabase.instance.close();
    final previous = _directory;
    if (previous != null && previous.existsSync()) {
      await previous.delete(recursive: true);
    }
    final directory = await Directory.systemTemp.createTemp('rondon_audit2_');
    _directory = directory;
    AppDatabase.databasePathOverride = join(directory.path, 'rondon.db');
  }

  static Future<void> cleanup() async {
    await AppDatabase.instance.close();
    final directory = _directory;
    if (directory != null && directory.existsSync()) {
      await directory.delete(recursive: true);
    }
    _directory = null;
    AppDatabase.databasePathOverride = null;
  }
}

Future<void> insertTemplate(
  Database db,
  String id, {
  int quota = 1,
  int minActive = 1,
  String policy = 'MIXED',
  String start = '20:00',
  String end = '00:00',
}) async {
  await db.insert('shift_templates', {
    'id': id,
    'name': 'Turno $id',
    'start_time': start,
    'end_time': end,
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

String dateString(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
