import 'package:client/core/cache/offline_mode_banner.dart';
import 'package:client/core/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OfflineModeBanner', () {
    testWidgets('displays last sync timestamp using warning tokens and triggers refresh', (
      tester,
    ) async {
      var refreshed = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: OfflineModeBanner(
              cachedAt: DateTime(2026, 12, 6, 14, 5),
              onRefresh: () => refreshed = true,
            ),
          ),
        ),
      );

      expect(find.textContaining('Modo offline'), findsOneWidget);
      expect(find.textContaining('06/12/2026 14:05'), findsOneWidget);
      expect(find.text('Atualizar'), findsOneWidget);

      await tester.tap(find.text('Atualizar'));
      await tester.pump();
      expect(refreshed, isTrue);
    });

    testWidgets('renders cleanly at 320px width with TextScaler 2.0 without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2.0),
            ),
            child: Scaffold(
              body: SizedBox(
                width: 320,
                child: OfflineModeBanner(
                  cachedAt: DateTime(2026, 12, 6, 14, 5),
                  onRefresh: () {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('uses high-contrast secondary DsButton in Dark Mode for WCAG AA compliance', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: OfflineModeBanner(
              cachedAt: DateTime(2026, 12, 6, 14, 5),
              onRefresh: () {},
            ),
          ),
        ),
      );

      final button = tester.widget<DsButton>(
        find.byKey(const Key('offline_banner_refresh_button')),
      );
      expect(button.variant, DsButtonVariant.secondary);
    });
  });
}
