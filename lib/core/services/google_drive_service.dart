import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartz/dartz.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import 'package:rondon/core/error/failures.dart';
import 'package:rondon/core/services/backup_service.dart';
import 'package:rondon/core/utils/app_logger.dart';

/// Google Drive backup using an installed-app OAuth loopback flow. This works
/// on Windows (unlike the mobile-only google_sign_in plugin) and keeps tokens
/// in the OS credential vault. It is backup/restore only; there is no
/// multi-device merge.
class GoogleDriveService {
  static const _scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const _credentialsKey = 'rondon.google.credentials';
  static const _lastUploadKey = 'rondon.google.lastUpload';
  static const _remoteName = 'rondon-backup.json';

  static const _clientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
  static const _clientSecret = String.fromEnvironment('GOOGLE_CLIENT_SECRET');

  final FlutterSecureStorage _storage;
  final BackupService backupService;

  GoogleDriveService({
    required this.backupService,
    FlutterSecureStorage? storage,
  }) : _storage = storage ?? const FlutterSecureStorage();

  bool get isConfigured => _clientId.isNotEmpty && _clientSecret.isNotEmpty;

  Future<bool> get isConnected async =>
      (await _storage.read(key: _credentialsKey)) != null;

  Future<void> signIn() async {
    if (!isConfigured) {
      throw const ValidationFailure(
        'Google Drive no está configurado en esta compilación. Faltan '
        'GOOGLE_CLIENT_ID y GOOGLE_CLIENT_SECRET.',
      );
    }
    final client = http.Client();
    try {
      final credentials = await obtainAccessCredentialsViaUserConsent(
        ClientId(_clientId, _clientSecret),
        const [_scope],
        client,
        (url) {
          unawaited(
            launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
          );
        },
      ).timeout(const Duration(minutes: 5));
      if (credentials.refreshToken == null) {
        throw const ValidationFailure(
          'Google no devolvió un token de larga duración. Vuelve a conectar '
          'la cuenta.',
        );
      }
      await _storage.write(
        key: _credentialsKey,
        value: jsonEncode(credentials.toJson()),
      );
      AppLogger.create('DRIVE', 'Google Drive connected');
    } finally {
      client.close();
    }
  }

  Future<void> signOut() async {
    final raw = await _storage.read(key: _credentialsKey);
    if (raw != null) {
      try {
        final credentials = AccessCredentials.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        final token = credentials.refreshToken ?? credentials.accessToken.data;
        await http.post(
          Uri.parse('https://oauth2.googleapis.com/revoke?token=$token'),
        );
      } catch (error) {
        AppLogger.error('DRIVE', 'Could not revoke Google token', error);
      }
    }
    await _storage.delete(key: _credentialsKey);
    await _storage.delete(key: _lastUploadKey);
  }

  Future<AuthClient?> _authorizedClient() async {
    if (!isConfigured) return null;
    final raw = await _storage.read(key: _credentialsKey);
    if (raw == null) return null;
    try {
      final credentials = AccessCredentials.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      final refreshToken = credentials.refreshToken;
      if (refreshToken == null) return null;
      return await clientViaRefreshToken(
        ClientId(_clientId, _clientSecret),
        refreshToken,
        const [_scope],
      );
    } catch (error) {
      AppLogger.error('DRIVE', 'Stored Google credentials are invalid', error);
      await _storage.delete(key: _credentialsKey);
      return null;
    }
  }

  Future<String?> readLastUploadDate() => _storage.read(key: _lastUploadKey);

  Future<void> _writeLastUploadDate(DateTime date) =>
      _storage.write(key: _lastUploadKey, value: _dateString(date));

  Future<Either<Failure, DateTime?>> uploadLatest({bool force = false}) async {
    if (!isConfigured) {
      return const Left(ValidationFailure('Google Drive no está configurado.'));
    }
    final client = await _authorizedClient();
    if (client == null) {
      return const Left(
        ValidationFailure('Conecta tu cuenta de Google primero.'),
      );
    }

    try {
      final today = _dateString(DateTime.now());
      if (!force && await readLastUploadDate() == today) {
        return const Right(null);
      }

      final local = await backupService.createBackup();
      final info = local.fold(
        (failure) => throw StateError(failure.message),
        (value) => value,
      );
      final bytes = await File(info.path).readAsBytes();
      final api = drive.DriveApi(client);
      final existing = await api.files.list(
        spaces: 'appDataFolder',
        q: "name = '$_remoteName' and trashed = false",
        $fields: 'files(id,name,modifiedTime)',
      );
      final media = drive.Media(
        Stream<List<int>>.value(bytes),
        bytes.length,
        contentType: 'application/json',
      );

      if (existing.files?.isNotEmpty == true) {
        final id = existing.files!.first.id!;
        await api.files.update(
          drive.File(),
          id,
          uploadMedia: media,
          $fields: 'id,modifiedTime',
        );
      } else {
        final file = drive.File()
          ..name = _remoteName
          ..parents = ['appDataFolder'];
        await api.files.create(
          file,
          uploadMedia: media,
          $fields: 'id,modifiedTime',
        );
      }

      await _writeLastUploadDate(DateTime.now());
      AppLogger.create('DRIVE', 'Backup uploaded to Google Drive');
      return Right(DateTime.now());
    } catch (error) {
      return Left(DatabaseFailure('No se pudo subir a Google Drive: $error'));
    } finally {
      client.close();
    }
  }

  Future<Either<Failure, DateTime?>> downloadLatest() async {
    if (!isConfigured) {
      return const Left(ValidationFailure('Google Drive no está configurado.'));
    }
    final client = await _authorizedClient();
    if (client == null) {
      return const Left(
        ValidationFailure('Conecta tu cuenta de Google primero.'),
      );
    }

    try {
      final api = drive.DriveApi(client);
      final existing = await api.files.list(
        spaces: 'appDataFolder',
        q: "name = '$_remoteName' and trashed = false",
        $fields: 'files(id,name,modifiedTime)',
      );
      final remote = existing.files?.isNotEmpty == true
          ? existing.files!.first
          : null;
      if (remote?.id == null) {
        return const Left(
          ValidationFailure('No hay ninguna copia en Google Drive.'),
        );
      }

      final media = await api.files.get(
        remote!.id!,
        downloadOptions: drive.DownloadOptions.fullMedia,
      ) as drive.Media;
      final bytes = <int>[];
      await for (final chunk in media.stream) {
        bytes.addAll(chunk);
      }

      final temp = File(
        p.join(
          Directory.systemTemp.path,
          'rondon-drive-${DateTime.now().millisecondsSinceEpoch}.json',
        ),
      );
      await temp.writeAsBytes(bytes, flush: true);
      final restored = await backupService.restoreBackup(temp.path);
      await temp.delete();
      if (restored.isLeft()) {
        final failure = restored.fold(
          (value) => value,
          (_) => throw StateError('unreachable'),
        );
        return Left(failure);
      }
      return Right(remote.modifiedTime);
    } catch (error) {
      return Left(
        DatabaseFailure('No se pudo restaurar desde Google Drive: $error'),
      );
    } finally {
      client.close();
    }
  }

  Future<Either<Failure, DateTime?>> remoteModifiedAt() async {
    final client = await _authorizedClient();
    if (client == null) return const Right(null);
    try {
      final api = drive.DriveApi(client);
      final existing = await api.files.list(
        spaces: 'appDataFolder',
        q: "name = '$_remoteName' and trashed = false",
        $fields: 'files(id,name,modifiedTime)',
      );
      final remote = existing.files?.isNotEmpty == true
          ? existing.files!.first
          : null;
      return Right(remote?.modifiedTime);
    } catch (error) {
      return Left(DatabaseFailure('No se pudo consultar Google Drive: $error'));
    } finally {
      client.close();
    }
  }

  String _dateString(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
