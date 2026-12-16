import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import 'package:rondon/core/theme/app_theme.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';
import 'package:rondon/features/shifts/presentation/pages/home_page.dart';
import 'package:rondon/injection_container.dart' as di;

import '../support/db_harness.dart';
import '../support/shift_fixtures.dart';

void main() {
  setUpAll(() async {
    DbHarness.initFfi();
    await initializeDateFormatting('es_ES', null);
    Intl.defaultLocale = 'es_ES';
    await DbHarness.reset();
    final db = await AppDatabase.instance.database;
    await insertTemplate(db, 'tpl-1', quota: 1);
    await insertNeighbor(db, 'n1', name: 'N1');
    final start = DateTime(2024, 1, 1);
    await db.transaction((txn) async {
      for (var index = 0; index < 260; index++) {
        final date = DateTime(start.year, start.month, start.day + index);
        final dateText =
            '${date.year.toString().padLeft(4, '0')}-'
            '${date.month.toString().padLeft(2, '0')}-'
            '${date.day.toString().padLeft(2, '0')}';
        await txn.insert('scheduled_shifts', {
          'id': 's-$index',
          'date': dateText,
          'shift_template_id': 'tpl-1',
          'status': 'PLANIFICADO',
        });
      }
    });
    await AppDatabase.instance.close();
    await di.init();
  });

  tearDownAll(() async {
    await AppDatabase.instance.close();
    await DbHarness.cleanup();
  });

  testWidgets('pending audits sheet pages until all 260 shifts are reachable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final cubit = di.sl<ShiftsCubit>();
    addTearDown(cubit.close);
    await tester.runAsync(() => cubit.loadDashboard());
    expect(cubit.state.pendingAuditTotal, 260);

    await tester.pumpWidget(
      BlocProvider<ShiftsCubit>.value(
        value: cubit,
        child: MaterialApp(theme: AppTheme.darkTheme, home: const HomePage()),
      ),
    );
    await tester.pumpAndSettle();

    final showAll = find.text('Ver las 260 pendientes');
    expect(showAll, findsOneWidget);
    await tester.ensureVisible(showAll);
    await tester.pumpAndSettle();
    await tester.tap(showAll);
    await _settleAsync(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining('Mostrando 1–100 de 260'), findsOneWidget);
    expect(cubit.state.pendingAuditShifts.length, 100);
    expect(cubit.state.pendingSheetShifts.length, 100);

    await tester.tap(find.text('Cargar más'));
    await _settleAsync(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Mostrando 1–200 de 260'), findsOneWidget);
    expect(cubit.state.pendingAuditShifts.length, 200);
    expect(cubit.state.pendingSheetShifts.length, 200);

    await tester.tap(find.text('Cargar más'));
    await _settleAsync(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Mostrando 1–260 de 260'), findsOneWidget);
    expect(find.text('Cargar más'), findsNothing);
    expect(cubit.state.pendingAuditShifts.length, 260);
    expect(cubit.state.pendingSheetShifts.length, 260);
    expect(
      cubit.state.pendingSheetShifts.map((shift) => shift.id).toSet().length,
      260,
    );
    expect(cubit.state.pendingSheetShifts.last.date, DateTime(2024, 1, 1));

    final oldestLabel = DateFormat(
      "EEE d 'de' MMM",
      'es_ES',
    ).format(DateTime(2024, 1, 1));
    await tester.scrollUntilVisible(
      find.text(oldestLabel),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text(oldestLabel), findsOneWidget);
  });
}

Future<void> _settleAsync(WidgetTester tester) async {
  for (var attempt = 0; attempt < 20; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    // HomePage always renders one coverage progress bar; the sheet adds a
    // second one only while its own page is loading.
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        find.byType(LinearProgressIndicator).evaluate().length <= 1) {
      await tester.pump(const Duration(milliseconds: 100));
      return;
    }
  }
  fail('La hoja sigue cargando después de 4 segundos.');
}
