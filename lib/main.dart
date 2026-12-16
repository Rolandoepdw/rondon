import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/services/database_recovery_service.dart';
import 'package:rondon/core/services/notification_service.dart';
import 'package:rondon/core/services/google_drive_service.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/app_theme.dart';
import 'package:rondon/core/utils/app_bloc_observer.dart';
import 'package:rondon/core/widgets/app_navigation.dart';
import 'package:rondon/features/neighbors/presentation/cubit/base_squads_cubit.dart';
import 'package:rondon/features/neighbors/presentation/cubit/neighbors_cubit.dart';
import 'package:rondon/features/neighbors/presentation/pages/neighbors_page.dart';
import 'package:rondon/features/notifications/data/reminder_coordinator.dart';
import 'package:rondon/features/settings/presentation/pages/settings_page.dart';
import 'package:rondon/features/shifts/presentation/cubit/shift_templates_cubit.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';
import 'package:rondon/features/shifts/presentation/pages/calendar_page.dart';
import 'package:rondon/features/shifts/presentation/pages/home_page.dart';
import 'package:rondon/features/startup/presentation/pages/migration_recovery_page.dart';
import 'package:rondon/injection_container.dart' as di;

void main() async {
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  WidgetsFlutterBinding.ensureInitialized();

  dev.log('Starting app on platform: ${Platform.operatingSystem}', name: 'APP');

  await initializeDateFormatting('es_ES', null);
  Intl.defaultLocale = 'es_ES';

  await di.init();

  try {
    await AppDatabase.instance.database;
  } on MigrationConflictException catch (error) {
    final path = await AppDatabase.instance.activePath();
    runApp(
      MigrationRecoveryApp(
        message: error.message,
        onPreserveCopy: () =>
            DatabaseRecoveryService().preserveRawCopy(sourcePath: path),
        onRetry: _retryStartup,
      ),
    );
    return;
  }

  try {
    await di.sl<NotificationService>().init();
    await di.sl<ReminderCoordinator>().requestPermissions();
  } catch (error, stack) {
    // Notifications are a convenience, never a reason to block the app.
    dev.log(
      'Notification initialization skipped: $error',
      name: 'NOTIFICATIONS',
      stackTrace: stack,
    );
  }

  Bloc.observer = AppBlocObserver();

  _launchRondonApp();
}

void _launchRondonApp() {
  runApp(const RondonApp());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(di.sl<ReminderCoordinator>().reschedule());
    unawaited(di.sl<GoogleDriveService>().uploadLatest());
  });
}

Future<String?> _retryStartup() async {
  try {
    await AppDatabase.instance.close();
    await AppDatabase.instance.database;
    _launchRondonApp();
    return null;
  } on MigrationConflictException catch (error) {
    return error.message;
  } catch (error) {
    return 'No se pudo abrir la base de datos todavía: $error';
  }
}

class RondonApp extends StatelessWidget {
  const RondonApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => di.sl<ShiftsCubit>()..loadDashboard()),
        BlocProvider(create: (_) => di.sl<NeighborsCubit>()..loadNeighbors()),
        BlocProvider(create: (_) => di.sl<ShiftTemplatesCubit>()),
        BlocProvider(create: (_) => di.sl<BaseSquadsCubit>()),
      ],
      child: MaterialApp(
        title: 'Rondón',
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('es', 'ES')],
        theme: AppTheme.darkTheme,
        home: const MainNavigationPage(),
      ),
    );
  }
}

class MainNavigationPage extends StatefulWidget {
  const MainNavigationPage({super.key});

  @override
  State<MainNavigationPage> createState() => _MainNavigationPageState();
}

class _MainNavigationPageState extends State<MainNavigationPage> {
  int _currentIndex = 0;
  StreamSubscription<String>? _notificationSubscription;

  @override
  void initState() {
    super.initState();
    _notificationSubscription = di.sl<NotificationService>().taps.listen(
      _handleNotificationPayload,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleNotificationPayload(
        di.sl<NotificationService>().takeLaunchPayload(),
      );
    });
  }

  @override
  void dispose() {
    _notificationSubscription?.cancel();
    super.dispose();
  }

  void _handleNotificationPayload(String? payload) {
    if (payload == null || !mounted) return;
    setState(() => _currentIndex = 0);
    context.read<ShiftsCubit>().loadDashboard();
  }

  static const _destinations = [
    AppNavDestination(
      icon: Icons.nightlight_outlined,
      selectedIcon: Icons.nightlight,
      label: 'Hoy',
    ),
    AppNavDestination(
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month,
      label: 'Calendario',
    ),
    AppNavDestination(
      icon: Icons.groups_outlined,
      selectedIcon: Icons.groups,
      label: 'Comunidad',
    ),
    AppNavDestination(
      icon: Icons.tune_outlined,
      selectedIcon: Icons.tune,
      label: 'Ajustes',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = const [
      HomePage(),
      CalendarPage(),
      NeighborsPage(),
      SettingsPage(),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        final content = BlocListener<ShiftsCubit, ShiftsState>(
          listenWhen: (previous, current) =>
              previous.successMessage != current.successMessage ||
              previous.errorMessage != current.errorMessage,
          listener: (context, state) {
            final message = state.errorMessage ?? state.successMessage;
            if (message == null) return;
            final isError = state.errorMessage != null;
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Row(
                    children: [
                      Icon(
                        isError
                            ? Icons.error_outline
                            : Icons.check_circle_outline,
                        color: isError ? AppColors.error : AppColors.success,
                        size: 20,
                      ),
                      const SizedBox(width: AppSizes.sm),
                      Expanded(child: Text(message)),
                    ],
                  ),
                ),
              );
            context.read<ShiftsCubit>().dismissMessage();
          },
          child: IndexedStack(index: _currentIndex, children: pages),
        );

        if (isWide) {
          return Scaffold(
            body: Row(
              children: [
                AppNavigationRail(
                  selectedIndex: _currentIndex,
                  onDestinationSelected: (index) =>
                      setState(() => _currentIndex = index),
                  destinations: _destinations,
                ),
                const VerticalDivider(width: 1),
                Expanded(child: content),
              ],
            ),
          );
        }

        return Scaffold(
          body: content,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (index) =>
                setState(() => _currentIndex = index),
            destinations: [
              for (final destination in _destinations)
                NavigationDestination(
                  icon: Icon(destination.icon),
                  selectedIcon: Icon(destination.selectedIcon),
                  label: destination.label,
                ),
            ],
          ),
        );
      },
    );
  }
}
