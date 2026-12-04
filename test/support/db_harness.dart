import 'dart:io';

import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';

class DbHarness {
  static Directory? _currentDirectory;

  static void initFfi() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  static Future<void> reset() async {
    final database = AppDatabase.instance;
    await database.close();

    final previous = _currentDirectory;
    if (previous != null && previous.existsSync()) {
      await previous.delete(recursive: true);
    }

    final directory = await Directory.systemTemp.createTemp('rondon_test_');
    _currentDirectory = directory;
    AppDatabase.databasePathOverride = join(directory.path, 'rondon.db');
  }

  static Future<void> cleanup() async {
    await AppDatabase.instance.close();
    final directory = _currentDirectory;
    if (directory != null && directory.existsSync()) {
      await directory.delete(recursive: true);
    }
    _currentDirectory = null;
    AppDatabase.databasePathOverride = null;
  }
}
