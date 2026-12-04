import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:rondon/core/theme/app_theme.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/core/utils/seed_scenario.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/data/repositories/shift_repository_impl.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';
import 'package:rondon/features/shifts/presentation/widgets/shift_editor_sheet.dart';
import 'package:rondon/injection_container.dart' as di;

void main() {
  late ScheduledShiftEntity shift;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('es_ES', null);
    Intl.defaultLocale = 'es_ES';
    final dbPath = await getDatabasesPath();
    await deleteDatabase(join(dbPath, 'rondon.db'));
    await DatabaseSeeder.load(SeedScenario.demoFull, anchor: DateTime.now());

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final repository = ShiftRepositoryImpl(appDatabase: AppDatabase.instance);
    final shifts = (await repository.getShiftsByDateRange(
      today,
      today,
    )).getOrElse(() => <ScheduledShiftEntity>[]);
    shift = shifts.firstWhere(
      (candidate) => candidate.status != ShiftStatus.auditado,
    );

    await AppDatabase.instance.close();
    await di.init();
  });

  testWidgets('shift editor opens and reaches the swap picker', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final shiftsCubit = di.sl<ShiftsCubit>();
    addTearDown(shiftsCubit.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: MultiBlocProvider(
          providers: [BlocProvider<ShiftsCubit>.value(value: shiftsCubit)],
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => context.showThemedBottomSheet(
                    child: ShiftEditorSheet(shift: shift),
                  ),
                  child: const Text('Abrir editor'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir editor'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Ajustar turno'), findsOneWidget);
    expect(find.text('Asignar a alguien'), findsOneWidget);
    expect(find.text('Intercambiar'), findsWidgets);

    final swapAction = find.text('Intercambiar').first;
    await tester.ensureVisible(swapAction);
    await tester.pump();
    await tester.tap(swapAction);
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 2)),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Elegir intercambio'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
  });
}
