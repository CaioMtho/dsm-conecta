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
  });
}
