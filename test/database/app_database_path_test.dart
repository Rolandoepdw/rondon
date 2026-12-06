import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:rondon/database/app_database.dart';

void main() {
  test(
    'desktop database path is not inside the ephemeral .dart_tool',
    () async {
      final base = await Directory.systemTemp.createTemp('rondon_path_');
      addTearDown(() async {
        if (base.existsSync()) await base.delete(recursive: true);
      });
      final path = await AppDatabase.resolveDefaultDatabasePath(
        windowsBase: base.path,
        migrateLegacy: false,
      );
      expect(path.contains('.dart_tool'), false);
      expect(path.endsWith('rondon.db'), true);
      expect(path.startsWith(base.path), true);
    },
  );
}
