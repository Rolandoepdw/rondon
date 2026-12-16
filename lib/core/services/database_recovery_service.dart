import 'dart:io';

import 'package:path/path.dart' as p;

/// Preserves the raw database file while a migration conflict prevents the app
/// from opening it. The original file is copied untouched next to the app's
/// regular backup folder so the operator can recover or inspect the legacy
/// data without an external tool.
class DatabaseRecoveryService {
  Future<String> preserveRawCopy({
    required String sourcePath,
    DateTime Function()? now,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException(
        'No se encontró el archivo de base de datos a copiar.',
        sourcePath,
      );
    }
    final directory = Directory(p.join(p.dirname(sourcePath), 'recovery'));
    await directory.create(recursive: true);
    final clock = (now ?? DateTime.now)();
    final stamp =
        '${clock.year.toString().padLeft(4, '0')}'
        '${clock.month.toString().padLeft(2, '0')}'
        '${clock.day.toString().padLeft(2, '0')}-'
        '${clock.hour.toString().padLeft(2, '0')}'
        '${clock.minute.toString().padLeft(2, '0')}'
        '${clock.second.toString().padLeft(2, '0')}-'
        '${clock.microsecond.toString().padLeft(6, '0')}';
    final target = await _claimRecoveryFile(directory, stamp);
    await source.copy(target.path);
    for (final suffix in ['-wal', '-shm']) {
      final sidecar = File('$sourcePath$suffix');
      if (await sidecar.exists()) {
        await sidecar.copy('${target.path}$suffix');
      }
    }
    return target.path;
  }

  Future<File> _claimRecoveryFile(Directory directory, String stamp) async {
    for (var attempt = 0; ; attempt++) {
      final suffix = attempt == 0 ? '' : '-$attempt';
      final candidate = File(
        p.join(directory.path, 'rondon-migration-recovery-$stamp$suffix.db'),
      );
      try {
        await candidate.create(exclusive: true);
        return candidate;
      } on FileSystemException {
        if (await candidate.exists()) continue;
        rethrow;
      }
    }
  }
}
