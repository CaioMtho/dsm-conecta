import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/privacy/privacy_storage.dart';
import 'package:client/features/design_system_gallery/design_system_gallery_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Widget buildApp({MediaQueryData? mediaQuery}) {
    return ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: Consumer(
        builder: (context, ref, _) {
          final mode = ref.watch(themeModeProvider);
          final app = MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: mode,
            home: const DesignSystemGalleryScreen(),
          );
          if (mediaQuery != null) {
            return MediaQuery(data: mediaQuery, child: app);
          }
          return app;
        },
      ),
    );
  }

  group('DesignSystemGalleryScreen', () {
    testWidgets('renders all showcase sections and toggles light/dark theme', (
      tester,
    ) async {
      await tester.pumpWidget(buildApp());
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Design System DSM Conecta'), findsOneWidget);
      expect(find.text('Paleta de Cores'), findsOneWidget);

      await tester.tap(find.byKey(DesignSystemGalleryScreen.themeToggleKey));
      await tester.pump(const Duration(milliseconds: 300));

      final container = ProviderScope.containerOf(
        tester.element(find.byType(DesignSystemGalleryScreen)),
      );
      expect(container.read(themeModeProvider), ThemeMode.dark);

      for (final section in [
        'Tipografia',
        'Botões',
        'Cards',
        'Campos de Texto',
        'Badges e Chips',
      ]) {
        await tester.scrollUntilVisible(
          find.text(section),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pump();
        expect(find.text(section), findsOneWidget);
      }
    });

    testWidgets('scrolls cleanly at TextScaler 2.0 on 320px width without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildApp(
          mediaQuery: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(2.0),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      for (var i = 0; i < 10; i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -400));
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(tester.takeException(), isNull);
    });

    testWidgets('toggles directly to light mode on first tap when system brightness is dark', (
      tester,
    ) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(buildApp());
      await tester.pump(const Duration(milliseconds: 300));

      final container = ProviderScope.containerOf(
        tester.element(find.byType(DesignSystemGalleryScreen)),
      );
      expect(container.read(themeModeProvider), ThemeMode.system);

      await tester.tap(find.byKey(DesignSystemGalleryScreen.themeToggleKey));
      await tester.pump(const Duration(milliseconds: 300));

      expect(container.read(themeModeProvider), ThemeMode.light);
    });
  });
}
