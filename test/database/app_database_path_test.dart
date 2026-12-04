import 'package:flutter_test/flutter_test.dart';

import 'package:rondon/database/app_database.dart';

void main() {
  test(
    'desktop database path is not inside the ephemeral .dart_tool',
    () async {
      final path = await AppDatabase.resolveDefaultDatabasePath();
      expect(path.contains('.dart_tool'), false);
      expect(path.endsWith('rondon.db'), true);
    },
  );
}
