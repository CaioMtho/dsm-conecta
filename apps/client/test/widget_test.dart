import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/navigation/app_shell.dart';
import 'package:client/core/privacy/privacy_storage.dart';
import 'package:client/core/sensors/sensor_providers.dart';
import 'package:client/core/telemetry/telemetry_gatekeeper.dart';
import 'package:client/features/design_system_gallery/design_system_gallery_screen.dart';
import 'package:client/features/privacy/consent_dialog.dart';
import 'package:client/features/settings/settings_screen.dart';
import 'package:client/features/status/mqtt_status_icon.dart';
import 'package:client/main.dart';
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

  testWidgets('shows ConsentDialog on startup when consent is undetermined', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          sensorSourcesProvider.overrideWithValue(const []),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ConsentDialog), findsOneWidget);
    expect(find.text('Privacidade e Consentimento'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MyApp)),
    );
    final gatekeeper = container.read(telemetryGatekeeperProvider);
    expect(gatekeeper.canEmitTelemetry(), isFalse);
  });

  testWidgets('renders MqttStatusIcon in AppBar', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          sensorSourcesProvider.overrideWithValue(const []),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MqttStatusIcon), findsOneWidget);
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('navigates to SettingsScreen when settings icon is tapped', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          sensorSourcesProvider.overrideWithValue(const []),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Aceitar Todos'));
    await tester.pumpAndSettle();

    expect(find.byType(ConsentDialog), findsNothing);

    await tester.tap(find.byKey(const Key('appbar_settings_button')));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_regenerate_session')));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('applies CPS AppTheme and opens DesignSystemGalleryScreen in debug mode', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          sensorSourcesProvider.overrideWithValue(const []),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme?.colorScheme.primary, AppColors.lightPrimary);
    expect(app.darkTheme?.colorScheme.primary, AppColors.darkPrimary);

    await tester.tap(find.text('Aceitar Todos'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('appbar_ds_gallery_button')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(DesignSystemGalleryScreen), findsOneWidget);
  });
}
