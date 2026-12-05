import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'package:rondon/core/theme/app_theme.dart';
import 'package:rondon/core/utils/database_seeder.dart';
import 'package:rondon/core/utils/seed_scenario.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/presentation/pages/change_log_page.dart';
import 'package:rondon/features/shifts/presentation/pages/schedule_exceptions_page.dart';
import 'package:rondon/injection_container.dart' as di;

import '../support/db_harness.dart';

void main() {
  setUpAll(() async {
    DbHarness.initFfi();
    await initializeDateFormatting('es_ES', null);
    Intl.defaultLocale = 'es_ES';
    await DbHarness.reset();
    await DatabaseSeeder.load(SeedScenario.demoFull, anchor: DateTime.now());
    final db = await AppDatabase.instance.database;
    await db.insert('schedule_change_log', {
      'id': 'log-ui',
      'action': 'ADD',
      'shift_id': 'shift-p0-tpl-early',
      'neighbor_id': 'n-010',
      'reason': 'Motivo de prueba',
      'created_at': '2026-11-01 10:00:00',
    });
    await AppDatabase.instance.close();
    await di.init();
  });

  tearDownAll(() async {
    await AppDatabase.instance.close();
    await DbHarness.cleanup();
  });

  testWidgets('change log page renders the history and its filters', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.darkTheme, home: const ChangeLogPage()),
    );
    await _settleAsync(tester);

    expect(find.text('Historial de cambios'), findsOneWidget);
    expect(find.text('Asignación'), findsWidgets);
    expect(find.textContaining('Motivo: Motivo de prueba'), findsOneWidget);
    expect(find.text('Vecino'), findsOneWidget);
  });

  testWidgets('calendar exceptions page shows the empty state and add dialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const ScheduleExceptionsPage(),
      ),
    );
    await _settleAsync(tester);

    expect(find.text('Noches sin ronda'), findsOneWidget);

    expect(find.text('Sin noches excluidas'), findsOneWidget);

    await tester.tap(find.text('Añadir excepción').last);
    await tester.pumpAndSettle();
    expect(find.text('Nueva excepción'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  });
}

Future<void> _settleAsync(WidgetTester tester) async {
  for (var attempt = 0; attempt < 12; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      await tester.pump(const Duration(milliseconds: 100));
      return;
    }
  }
  fail('Las pantallas siguen cargando después de 3.6 segundos.');
}
