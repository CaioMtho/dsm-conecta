import 'package:client/core/privacy/privacy_storage.dart';
import 'package:client/features/privacy/consent_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/golden_test_harness.dart';

void main() {
  group('GoldenTestHarness', () {
    testGoldenMatrix(
      description: 'ConsentDialog renders across viewports and themes',
      goldenName: 'consent_dialog',
      wrapInScaffold: true,
      overridesBuilder: () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        return [sharedPreferencesProvider.overrideWithValue(prefs)];
      },
      builder: (_) => const ConsentDialog(),
      afterPump: (tester) async {
        expect(find.byType(ConsentDialog), findsOneWidget);
      },
    );

    testWidgets('applies requested viewport size and dark theme', (
      tester,
    ) async {
      await pumpGoldenWidget(
        tester,
        viewport: GoldenViewport.desktop,
        brightness: Brightness.dark,
        wrapInScaffold: true,
        child: const Center(child: Text('DSM Conecta')),
      );

      final context = tester.element(find.text('DSM Conecta'));
      expect(MediaQuery.sizeOf(context), GoldenViewport.desktop.size);
      expect(Theme.of(context).brightness, Brightness.dark);
    });

    testWidgets('supports settle=false for continuous animations', (
      tester,
    ) async {
      await pumpGoldenWidget(
        tester,
        wrapInScaffold: true,
        settle: false,
        child: const Center(child: CircularProgressIndicator()),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testGoldenMatrix(
      description: 'ConsentDialog supports custom themeBuilder',
      goldenName: 'consent_dialog_custom_theme',
      viewports: const [GoldenViewport.mobile],
      brightnesses: const [Brightness.light],
      themeBuilder: (brightness) => ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: brightness,
        ),
        useMaterial3: true,
        platform: TargetPlatform.android,
      ),
      wrapInScaffold: true,
      overridesBuilder: () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        return [sharedPreferencesProvider.overrideWithValue(prefs)];
      },
      builder: (_) => const ConsentDialog(),
      afterPump: (tester) async {
        final expectedScheme = ColorScheme.fromSeed(
          seedColor: Colors.teal,
        );
        final context = tester.element(find.byType(ConsentDialog));
        expect(Theme.of(context).colorScheme.primary, expectedScheme.primary);
      },
    );
  });
}
