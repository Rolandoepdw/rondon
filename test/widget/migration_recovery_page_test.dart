import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rondon/core/theme/app_theme.dart';
import 'package:rondon/features/startup/presentation/pages/migration_recovery_page.dart';

void main() {
  testWidgets('migration recovery page lets the user copy data and retry', (
    tester,
  ) async {
    var copied = false;
    var retried = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: MigrationRecoveryPage(
          message:
              'No se puede actualizar la base de datos: hay decisiones '
              'incompatibles.',
          onPreserveCopy: () async {
            copied = true;
            return '/tmp/rondon/recovery/rondon-migration-recovery.db';
          },
          onRetry: () async {
            retried = true;
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No se pudo actualizar la base de datos'), findsOneWidget);
    expect(find.textContaining('decisiones incompatibles'), findsOneWidget);
    expect(find.text('Guardar copia de la base'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);

    await tester.tap(find.text('Guardar copia de la base'));
    await tester.pumpAndSettle();
    expect(copied, true);
    expect(
      find.text('/tmp/rondon/recovery/rondon-migration-recovery.db'),
      findsOneWidget,
    );

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(retried, true);
    expect(
      find.text('La base ya se puede abrir. Reiniciando...'),
      findsOneWidget,
    );
  });
}
