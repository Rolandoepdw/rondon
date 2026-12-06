import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/services/backup_service.dart';
import 'package:rondon/core/services/google_drive_service.dart';
import 'package:rondon/core/error/failures.dart';
import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/core/utils/seed_scenario.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_card.dart';
import 'package:rondon/core/widgets/app_page_header.dart';
import 'package:rondon/core/widgets/app_text_field.dart';
import 'package:rondon/features/neighbors/presentation/cubit/base_squads_cubit.dart';
import 'package:rondon/features/neighbors/presentation/cubit/neighbors_cubit.dart';
import 'package:rondon/features/notifications/data/reminder_coordinator.dart';
import 'package:rondon/features/settings/domain/repositories/settings_repository.dart';
import 'package:rondon/features/shifts/presentation/cubit/shift_templates_cubit.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';
import 'package:rondon/features/shifts/presentation/pages/change_log_page.dart';
import 'package:rondon/features/shifts/presentation/pages/schedule_exceptions_page.dart';
import 'package:rondon/injection_container.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _settingsRepo = sl<ISettingsRepository>();

  int _minDays = 3;
  bool _allowUnderQuota = true;
  String _morningTime = '08:00';
  String _eveningTime = '20:00';
  bool _notificationsEnabled = true;
  bool _morningReminderEnabled = true;
  bool _eveningReminderEnabled = true;
  bool _driveConfigured = false;
  bool _driveConnected = false;
  DateTime? _driveRemoteModified;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final days = await _settingsRepo.getMinDaysBetweenShifts();
    final underQuota = await _settingsRepo.getAllowUnderQuota();
    final morning = await _settingsRepo.getMorningNotificationTime();
    final evening = await _settingsRepo.getEveningNotificationTime();
    final notifications = await _settingsRepo.getNotificationsEnabled();
    final morningEnabled = await _settingsRepo.getMorningReminderEnabled();
    final eveningEnabled = await _settingsRepo.getEveningReminderEnabled();

    if (!mounted) return;
    setState(() {
      _minDays = days.getOrElse(() => 3);
      _allowUnderQuota = underQuota.getOrElse(() => true);
      _morningTime = morning.getOrElse(() => '08:00');
      _eveningTime = evening.getOrElse(() => '20:00');
      _notificationsEnabled = notifications.getOrElse(() => true);
      _morningReminderEnabled = morningEnabled.getOrElse(() => true);
      _eveningReminderEnabled = eveningEnabled.getOrElse(() => true);
    });
    await _loadDriveStatus();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.contentMaxWidth,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.lg,
                AppSizes.lg,
                AppSizes.lg,
                AppSizes.xxl,
              ),
              children: [
                AppPageHeader(
                  compact: true,
                  eyebrow: 'Configuración',
                  title: 'Ajustes',
                  subtitle: 'Reglas de descanso, déficit y recordatorios del sistema.',
                ),
                const SizedBox(height: AppSizes.xl),
                _Section(
                  title: 'Reglas de la guardia',
                  description: 'Cómo se reparten los turnos y cuándo se permite operar con menos gente.',
                  children: [
                    _SettingRow(
                      icon: Icons.event_repeat_outlined,
                      title: 'Días mínimos de descanso',
                      value: '$_minDays días',
                      subtitle:
                          'Nadie vuelve a una guardia antes de este intervalo.',
                      onTap: () => _showMinDaysDialog(context),
                    ),
                    const Divider(),
                    _SwitchRow(
                      icon: Icons.person_off_outlined,
                      title: 'Permitir déficit de personal',
                      subtitle: 'Si está desactivado, no se puede cerrar una vacante sin sustituto.',
                      value: _allowUnderQuota,
                      onChanged: (value) async {
                        final result = await _settingsRepo.setAllowUnderQuota(
                          value,
                        );
                        if (!mounted) return;
                        if (result.isLeft()) {
                          _showWriteError(
                            result.fold(
                              (failure) => failure.message,
                              (_) => '',
                            ),
                          );
                          return;
                        }
                        setState(() => _allowUnderQuota = value);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: AppSizes.lg),
                _Section(
                  title: 'Recordatorios',
                  description: 'Avisos locales de auditorías pendientes y de la guardia de cada noche.',
                  children: [
                    _SwitchRow(
                      icon: Icons.notifications_active_outlined,
                      title: 'Activar recordatorios',
                      subtitle: 'Programa avisos aunque la app esté cerrada.',
                      value: _notificationsEnabled,
                      onChanged: _setNotificationsEnabled,
                    ),
                    const Divider(),
                    _SwitchRow(
                      icon: Icons.wb_twilight_outlined,
                      title: 'Aviso de la mañana',
                      subtitle: 'Auditorías pendientes de la noche anterior.',
                      value: _morningReminderEnabled,
                      onChanged: _setMorningEnabled,
                    ),
                    _SettingRow(
                      icon: Icons.schedule_outlined,
                      title: 'Hora del aviso matutino',
                      value: _morningTime,
                      subtitle: 'Se recalcula al abrir la app o cambiar datos.',
                      onTap: () => _showTimeDialog(context, isMorning: true),
                    ),
                    const Divider(),
                    _SwitchRow(
                      icon: Icons.nightlight_outlined,
                      title: 'Aviso de la noche',
                      subtitle: 'Quiénes tienen guardia hoy.',
                      value: _eveningReminderEnabled,
                      onChanged: _setEveningEnabled,
                    ),
                    _SettingRow(
                      icon: Icons.schedule_outlined,
                      title: 'Hora del aviso nocturno',
                      value: _eveningTime,
                      subtitle: 'Se recalcula al abrir la app o cambiar datos.',
                      onTap: () => _showTimeDialog(context, isMorning: false),
                    ),
                    const Divider(),
                    _SettingRow(
                      icon: Icons.send_outlined,
                      title: 'Probar notificación',
                      value: 'Enviar',
                      subtitle:
                          'Comprueba permisos y sonido en este dispositivo.',
                      onTap: _testNotification,
                    ),
                  ],
                ),
                const SizedBox(height: AppSizes.lg),
                _Section(
                  title: 'Planificación e historial',
                  description: 'Excepciones del calendario y trazabilidad de cada cambio manual.',
                  children: [
                    _SettingRow(
                      icon: Icons.event_busy_outlined,
                      title: 'Noches sin ronda',
                      value: 'Excepciones',
                      subtitle: 'Festivos o fechas en las que no se debe planificar guardia.',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ScheduleExceptionsPage(),
                        ),
                      ),
                    ),
                    const Divider(),
                    _SettingRow(
                      icon: Icons.history_outlined,
                      title: 'Historial de cambios',
                      value: 'Trazabilidad',
                      subtitle:
                          'Quién entró, salió o se movió, con fecha y motivo.',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ChangeLogPage(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSizes.lg),
                _Section(
                  title: 'Datos locales',
                  description: 'Todo se guarda en este dispositivo. Puedes sembrar un barrio de prueba, crear una copia o vaciar la base.',
                  children: [
                    _SettingRow(
                      icon: Icons.dataset_outlined,
                      title: 'Cargar escenario de prueba',
                      value: 'Demo',
                      subtitle: 'Datos deterministas para probar turnos, déficit, género, auditoría e intercambios.',
                      onTap: () => _showScenarioPicker(context),
                    ),
                    const Divider(),
                    _SettingRow(
                      icon: Icons.backup_outlined,
                      title: 'Crear copia de seguridad',
                      value: 'JSON',
                      subtitle: 'Guarda vecinos, turnos, auditorías e historial en un archivo validado.',
                      onTap: _createBackup,
                    ),
                    const Divider(),
                    _SettingRow(
                      icon: Icons.restore_outlined,
                      title: 'Restaurar copia',
                      value: 'JSON',
                      subtitle: 'Reemplaza los datos actuales por una copia anterior.',
                      onTap: _showRestorePicker,
                    ),
                    const Divider(),
                    _SettingRow(
                      icon: Icons.file_download_outlined,
                      title: 'Exportar copia a archivo',
                      value: 'Archivo',
                      subtitle:
                          'Guarda una copia JSON en la carpeta que elijas.',
                      onTap: _exportBackupToFile,
                    ),
                    const Divider(),
                    _SettingRow(
                      icon: Icons.file_upload_outlined,
                      title: 'Importar copia desde archivo',
                      value: 'Archivo',
                      subtitle: 'Restaura una copia JSON que tengas guardada.',
                      onTap: _importBackupFromFile,
                    ),
                    const Divider(),
                    _SettingRow(
                      icon: Icons.delete_sweep_outlined,
                      title: 'Vaciar base de datos',
                      value: 'Irreversible',
                      danger: true,
                      subtitle: 'Elimina vecinos, turnos y todo el historial de puntos.',
                      onTap: () => _confirmAction(
                        context,
                        'Vaciar base de datos',
                        'Esta acción elimina todos los vecinos, turnos e historial. No se puede deshacer. Crea una copia antes si quieres conservarlo.',
                        () => DatabaseSeeder.clearDatabase(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSizes.lg),
                _Section(
                  title: 'Google Drive',
                  description: 'Respaldo y restauración. No sincroniza edits entre dispositivos.',
                  children: [
                    _SettingRow(
                      icon: Icons.cloud_outlined,
                      title: _driveStatusTitle,
                      value: _driveStatusValue,
                      subtitle: _driveRemoteModified == null
                          ? 'Sin copia remota detectada.'
                          : 'Última copia remota: '
                                '${DateFormat("d MMM yyyy · HH:mm", 'es_ES').format(_driveRemoteModified!)}',
                      onTap: _loadDriveStatus,
                    ),
                    const Divider(),
                    _SettingRow(
                      icon: _driveConnected
                          ? Icons.logout_outlined
                          : Icons.login_outlined,
                      title: _driveConnected
                          ? 'Desconectar Google'
                          : 'Conectar con Google',
                      value: _driveConnected ? 'Cuenta' : 'OAuth',
                      subtitle: _driveConfigured
                          ? 'La copia se guarda en la carpeta privada de Rondón en tu Drive.'
                          : 'Faltan GOOGLE_CLIENT_ID y GOOGLE_CLIENT_SECRET en la compilación.',
                      onTap: _driveConnected ? _disconnectDrive : _connectDrive,
                    ),
                    const Divider(),
                    _SettingRow(
                      icon: Icons.cloud_upload_outlined,
                      title: 'Subir copia ahora',
                      value: 'Drive',
                      subtitle: 'Fuerza una actualización de la copia remota.',
                      onTap: _uploadDriveNow,
                    ),
                    const Divider(),
                    _SettingRow(
                      icon: Icons.cloud_download_outlined,
                      title: 'Restaurar desde Drive',
                      value: 'Drive',
                      subtitle:
                          'Reemplaza los datos actuales por la copia remota.',
                      onTap: _restoreFromDrive,
                    ),
                  ],
                ),
                const SizedBox(height: AppSizes.xl),
                Center(
                  child: Column(
                    children: [
                      Text('Rondón 1.3', style: context.textTheme.bodySmall),
                      const SizedBox(height: 2),
                      Text(
                        'Guardia vecinal, datos en tu dispositivo.',
                        style: context.textTheme.bodySmall?.copyWith(
                          color: AppColors.onSurfaceMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String get _driveStatusTitle {
    if (!_driveConfigured) return 'Google Drive no configurado';
    return _driveConnected
        ? 'Google Drive conectado'
        : 'Google Drive sin conectar';
  }

  String get _driveStatusValue {
    if (!_driveConfigured) return 'Config.';
    return _driveConnected ? 'Activo' : 'Pendiente';
  }

  Future<void> _loadDriveStatus() async {
    final drive = sl<GoogleDriveService>();
    final connected = await drive.isConnected;
    final remote = await drive.remoteModifiedAt();
    if (!mounted) return;
    setState(() {
      _driveConfigured = drive.isConfigured;
      _driveConnected = connected;
      _driveRemoteModified = remote.getOrElse(() => null);
    });
  }

  Future<void> _exportBackupToFile() async {
    try {
      final path = await FilePicker.saveFile(
        dialogTitle: 'Guardar copia de Rondón',
        fileName:
            'rondon-backup-${DateFormat('yyyyMMdd-HHmm').format(DateTime.now())}.json',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (path == null) return;
      final result = await sl<BackupService>().exportToFile(path);
      if (!mounted) return;
      result.fold(
        (failure) => _showWriteError(failure.message),
        (info) => _showWriteError('Copia exportada: ${info.fileName}'),
      );
    } catch (error) {
      if (!mounted) return;
      _showWriteError('No se pudo exportar la copia: $error');
    }
  }

  Future<void> _importBackupFromFile() async {
    try {
      final picked = await FilePicker.pickFiles(
        dialogTitle: 'Elegir copia de Rondón',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      final path = picked?.files.single.path;
      if (path == null) return;
      if (!mounted) return;
      _confirmFileRestore(path);
    } catch (error) {
      if (!mounted) return;
      _showWriteError('No se pudo abrir el selector de archivos: $error');
    }
  }

  void _confirmFileRestore(String path) {
    final messenger = ScaffoldMessenger.of(context);
    context.showThemedDialog(
      title: const Text('Importar copia'),
      content: const Text(
        'La copia reemplazará todos los datos actuales. La operación es '
        'transaccional: si falla, no cambia nada.',
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.danger(
          label: 'Importar',
          onPressed: () async {
            Navigator.pop(context);
            final result = await sl<BackupService>().restoreBackup(path);
            if (!mounted) return;
            result.fold(
              (failure) => messenger.showSnackBar(
                SnackBar(content: Text(failure.message)),
              ),
              (_) async {
                await _refreshAllCubits();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Copia importada. Se guardó una copia del estado anterior.',
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Future<void> _connectDrive() async {
    final drive = sl<GoogleDriveService>();
    if (!drive.isConfigured) {
      _showWriteError(
        'Google Drive no está configurado en esta compilación. Añade '
        'GOOGLE_CLIENT_ID y GOOGLE_CLIENT_SECRET al compilar.',
      );
      return;
    }
    try {
      await drive.signIn();
      final uploaded = await drive.uploadLatest(force: true);
      if (!mounted) return;
      uploaded.fold(
        (failure) => _showWriteError(failure.message),
        (_) => _showWriteError('Google Drive conectado y copia subida.'),
      );
      await _loadDriveStatus();
    } on Failure catch (failure) {
      if (!mounted) return;
      _showWriteError(failure.message);
    } catch (error) {
      if (!mounted) return;
      _showWriteError('No se pudo conectar Google Drive: $error');
    }
  }

  void _disconnectDrive() {
    final messenger = ScaffoldMessenger.of(context);
    context.showThemedDialog(
      title: const Text('Desconectar Google'),
      content: const Text(
        'Se borrarán las credenciales de este dispositivo. La copia que ya '
        'está en Drive no se elimina.',
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.danger(
          label: 'Desconectar',
          onPressed: () async {
            Navigator.pop(context);
            await sl<GoogleDriveService>().signOut();
            await _loadDriveStatus();
            if (!mounted) return;
            messenger.showSnackBar(
              const SnackBar(content: Text('Google Drive desconectado.')),
            );
          },
        ),
      ],
    );
  }

  Future<void> _uploadDriveNow() async {
    final result = await sl<GoogleDriveService>().uploadLatest(force: true);
    if (!mounted) return;
    result.fold((failure) => _showWriteError(failure.message), (_) {
      _showWriteError('Copia subida a Google Drive.');
      _loadDriveStatus();
    });
  }

  void _restoreFromDrive() {
    final messenger = ScaffoldMessenger.of(context);
    context.showThemedDialog(
      title: const Text('Restaurar desde Google Drive'),
      content: const Text(
        'La copia remota reemplazará todos los datos actuales. No hay '
        'sincronización entre dispositivos: es una restauración completa.',
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.danger(
          label: 'Restaurar',
          onPressed: () async {
            Navigator.pop(context);
            final result = await sl<GoogleDriveService>().downloadLatest();
            if (!mounted) return;
            result.fold(
              (failure) => messenger.showSnackBar(
                SnackBar(content: Text(failure.message)),
              ),
              (_) async {
                await _refreshAllCubits();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Copia restaurada desde Drive. Se guardó una copia del estado anterior.',
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Future<void> _createBackup() async {
    final result = await sl<BackupService>().createBackup();
    if (!mounted) return;
    result.fold((failure) => _showWriteError(failure.message), (info) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Copia creada: ${info.fileName}'),
          action: SnackBarAction(
            label: 'Ver carpeta',
            onPressed: () => _showWriteError('Archivo: ${info.path}'),
          ),
        ),
      );
    });
  }

  Future<void> _showRestorePicker() async {
    final result = await sl<BackupService>().listBackups();
    if (!mounted) return;
    final backups = result.getOrElse(() => const <BackupFileInfo>[]);
    if (backups.isEmpty) {
      _showWriteError('No hay copias de seguridad guardadas.');
      return;
    }

    context.showThemedBottomSheet(
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSizes.lg,
            AppSizes.md,
            AppSizes.lg,
            AppSizes.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Restaurar copia', style: context.textTheme.titleLarge),
              const SizedBox(height: AppSizes.xs),
              Text(
                'La copia reemplaza todos los datos actuales. '
                'La operación es transaccional: si falla, no cambia nada.',
                style: context.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSizes.md),
              Flexible(
                child: SizedBox(
                  height: MediaQuery.sizeOf(context).height * 0.5,
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: backups.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (context, index) {
                      final backup = backups[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.description_outlined),
                        title: Text(backup.fileName),
                        subtitle: Text(
                          '${DateFormat("d MMM yyyy · HH:mm", 'es_ES').format(backup.createdAt)}'
                          ' · ${_formatBytes(backup.sizeBytes)}',
                        ),
                        trailing: const Icon(Icons.restore),
                        onTap: () {
                          Navigator.pop(context);
                          _confirmRestore(backup);
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmRestore(BackupFileInfo backup) {
    final messenger = ScaffoldMessenger.of(context);
    context.showThemedDialog(
      title: const Text('Restaurar copia'),
      content: Text(
        'Se reemplazarán todos los datos actuales por "${backup.fileName}". '
        'Crea una copia del estado actual si quieres poder volver atrás.',
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.danger(
          label: 'Restaurar',
          onPressed: () async {
            Navigator.pop(context);
            final result = await sl<BackupService>().restoreBackup(backup.path);
            if (!mounted) return;
            result.fold(
              (failure) => messenger.showSnackBar(
                SnackBar(content: Text(failure.message)),
              ),
              (_) async {
                await _refreshAllCubits();
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Copia restaurada. Se guardó una copia del estado anterior.',
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _setNotificationsEnabled(bool value) async {
    final result = await _settingsRepo.setNotificationsEnabled(value);
    if (!mounted) return;
    if (result.isLeft()) {
      _showWriteError(result.fold((failure) => failure.message, (_) => ''));
      return;
    }
    setState(() => _notificationsEnabled = value);
    final coordinator = sl<ReminderCoordinator>();
    if (value) {
      await coordinator.requestPermissions(requestExactAlarms: true);
    }
    await coordinator.reschedule();
  }

  Future<void> _setMorningEnabled(bool value) async {
    final result = await _settingsRepo.setMorningReminderEnabled(value);
    if (!mounted) return;
    if (result.isLeft()) {
      _showWriteError(result.fold((failure) => failure.message, (_) => ''));
      return;
    }
    setState(() => _morningReminderEnabled = value);
    await sl<ReminderCoordinator>().reschedule();
  }

  Future<void> _setEveningEnabled(bool value) async {
    final result = await _settingsRepo.setEveningReminderEnabled(value);
    if (!mounted) return;
    if (result.isLeft()) {
      _showWriteError(result.fold((failure) => failure.message, (_) => ''));
      return;
    }
    setState(() => _eveningReminderEnabled = value);
    await sl<ReminderCoordinator>().reschedule();
  }

  Future<void> _testNotification() async {
    final coordinator = sl<ReminderCoordinator>();
    await coordinator.requestPermissions(requestExactAlarms: true);
    await coordinator.sendTest();
    if (!mounted) return;
    _showWriteError(
      'Notificación de prueba enviada. Si no aparece, revisa los permisos '
      'de notificaciones del sistema.',
    );
  }

  Future<void> _refreshAllCubits() async {
    if (!mounted) return;
    context.read<NeighborsCubit>().loadNeighbors();
    context.read<BaseSquadsCubit>().loadBaseSquads();
    context.read<ShiftTemplatesCubit>().loadShiftTemplates();
    await context.read<ShiftsCubit>().refreshAll();
    await _loadSettings();
  }

  void _showMinDaysDialog(BuildContext dialogContext) {
    final controller = TextEditingController(text: _minDays.toString());
    dialogContext.showThemedDialog(
      title: const Text('Días de descanso'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cuántos días completos debe descansar un vecino entre dos guardias.',
            style: context.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSizes.md),
          AppTextField(
            label: 'Días mínimos',
            controller: controller,
            keyboardType: TextInputType.number,
            hint: 'Ej: 3',
          ),
        ],
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(dialogContext),
        ),
        AppButton.primary(
          label: 'Guardar',
          onPressed: () async {
            final value = int.tryParse(controller.text);
            if (value == null || value < 1 || value > 30) {
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Usa un número entre 1 y 30 días. El mínimo es 1: '
                    'nadie puede doblar turno.',
                  ),
                ),
              );
              return;
            }
            final result = await _settingsRepo.setMinDaysBetweenShifts(value);
            if (!mounted) return;
            if (result.isLeft()) {
              _showWriteError(
                result.fold((failure) => failure.message, (_) => ''),
              );
              return;
            }
            setState(() => _minDays = value);
            if (!dialogContext.mounted) return;
            Navigator.pop(dialogContext);
          },
        ),
      ],
    );
  }

  void _showTimeDialog(BuildContext dialogContext, {required bool isMorning}) {
    final initialTime = isMorning ? _morningTime : _eveningTime;
    final parts = initialTime.split(':');
    final time = TimeOfDay(
      hour: int.parse(parts[0]),
      minute: int.parse(parts[1]),
    );

    showTimePicker(
      context: dialogContext,
      initialTime: time,
      builder: (context, child) => Theme(
        data: context.theme.copyWith(
          timePickerTheme: TimePickerThemeData(
            backgroundColor: AppColors.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSizes.radiusLg),
              side: const BorderSide(color: AppColors.outlineSoft),
            ),
            dialBackgroundColor: AppColors.surfaceContainerLow,
            hourMinuteColor: AppColors.surfaceContainerLow,
            dayPeriodColor: AppColors.primarySoft,
          ),
        ),
        child: child!,
      ),
    ).then((picked) async {
      if (picked == null) return;
      final newTime =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      if (isMorning) {
        final result = await _settingsRepo.setMorningNotificationTime(newTime);
        if (!mounted) return;
        if (result.isLeft()) {
          _showWriteError(result.fold((failure) => failure.message, (_) => ''));
          return;
        }
        setState(() => _morningTime = newTime);
        await sl<ReminderCoordinator>().reschedule();
      } else {
        final result = await _settingsRepo.setEveningNotificationTime(newTime);
        if (!mounted) return;
        if (result.isLeft()) {
          _showWriteError(result.fold((failure) => failure.message, (_) => ''));
          return;
        }
        setState(() => _eveningTime = newTime);
        await sl<ReminderCoordinator>().reschedule();
      }
    });
  }

  void _showWriteError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _showScenarioPicker(BuildContext sheetContext) {
    sheetContext.showThemedBottomSheet(
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSizes.lg,
            AppSizes.md,
            AppSizes.lg,
            AppSizes.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Escenarios de prueba', style: context.textTheme.titleLarge),
              const SizedBox(height: AppSizes.xs),
              Text(
                'Reemplaza los datos actuales por un escenario determinista. '
                'Úsalo para demos y pruebas manuales.',
                style: context.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSizes.md),
              SizedBox(
                height: MediaQuery.sizeOf(sheetContext).height * 0.55,
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: SeedScenario.values.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, index) {
                    final scenario = SeedScenario.values[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        scenario == SeedScenario.empty
                            ? Icons.delete_sweep_outlined
                            : Icons.dataset_outlined,
                        color: scenario == SeedScenario.empty
                            ? AppColors.error
                            : AppColors.primary,
                      ),
                      title: Text(scenario.label),
                      subtitle: Text(scenario.description),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _confirmAction(
                          context,
                          'Cargar ${scenario.label}',
                          'Se borrarán los datos actuales y se cargará el escenario "${scenario.label}".',
                          () => DatabaseSeeder.load(scenario),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmAction(
    BuildContext dialogContext,
    String title,
    String message,
    Future<void> Function() action,
  ) {
    final messenger = ScaffoldMessenger.of(dialogContext);
    dialogContext.showThemedDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(dialogContext),
        ),
        AppButton.danger(
          label: 'Confirmar',
          onPressed: () async {
            Navigator.pop(dialogContext);
            await action();
            await _refreshAllCubits();
            messenger.showSnackBar(SnackBar(content: Text('Listo: $title')));
          },
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final String description;
  final List<Widget> children;

  const _Section({
    required this.title,
    required this.description,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSizes.lg,
              AppSizes.lg,
              AppSizes.lg,
              AppSizes.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(description, style: context.textTheme.bodySmall),
              ],
            ),
          ),
          for (final child in children) child,
          const SizedBox(height: AppSizes.xs),
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final VoidCallback onTap;
  final bool danger;

  const _SettingRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final tint = danger ? AppColors.error : AppColors.primary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSizes.lg,
          vertical: AppSizes.md,
        ),
        child: Row(
          children: [
            _IconBox(icon: icon, color: tint),
            const SizedBox(width: AppSizes.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: context.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: context.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: AppSizes.sm),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.sm,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppSizes.radiusFull),
                border: Border.all(color: AppColors.outlineSoft),
              ),
              child: Text(
                value,
                style: context.textTheme.labelSmall?.copyWith(
                  color: danger ? AppColors.error : AppColors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: AppSizes.xs),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: AppColors.onSurfaceMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSizes.lg,
        vertical: AppSizes.sm,
      ),
      child: Row(
        children: [
          _IconBox(icon: icon, color: AppColors.primary),
          const SizedBox(width: AppSizes.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: context.textTheme.bodySmall),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _IconBox extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _IconBox({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Icon(icon, color: color, size: 19),
    );
  }
}
