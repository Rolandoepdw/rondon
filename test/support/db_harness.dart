import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/database/app_database.dart';

class DbHarness {
  static void initFfi() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  static Future<void> reset() async {
    final database = AppDatabase.instance;
    await database.close();
    final path = await getDatabasesPath();
    await deleteDatabase(join(path, 'rondon.db'));
  }
}
