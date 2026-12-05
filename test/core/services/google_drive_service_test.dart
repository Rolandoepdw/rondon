import 'package:flutter_test/flutter_test.dart';

import 'package:rondon/core/services/backup_service.dart';
import 'package:rondon/core/services/google_drive_service.dart';
import 'package:rondon/database/app_database.dart';

void main() {
  test('Drive is disabled when no OAuth client is compiled in', () async {
    final service = GoogleDriveService(
      backupService: BackupService(appDatabase: AppDatabase.instance),
    );

    expect(service.isConfigured, false);
    expect((await service.uploadLatest()).isLeft(), true);
    expect((await service.downloadLatest()).isLeft(), true);
    expect((await service.remoteModifiedAt()).isRight(), true);
  });
}
