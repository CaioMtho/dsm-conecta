import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/navigation/app_router.dart';
import 'package:client/core/navigation/app_routes.dart';
import 'package:client/core/navigation/telemetry_route_observer.dart';
import 'package:client/core/network/mqtt/mqtt_connection_status.dart';
import 'package:client/core/network/mqtt/mqtt_service.dart';
import 'package:client/core/privacy/privacy_storage.dart';
import 'package:client/core/telemetry/telemetry_dispatcher.dart';
import 'package:client/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingTelemetryDispatcher extends Fake implements TelemetryDispatcher {
  final List<String> trackedScreens = [];

  @override
  Future<bool> dispatchScreenInteraction({
    required String screenName,
    required double durationSeconds,
  }) async {
    trackedScreens.add(screenName);
    return true;
  }
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('AppRouter', () {
    testWidgets('resolves public, detail and admin named routes with single Navigator', (
      tester,
    ) async {
      final dispatcher = _RecordingTelemetryDispatcher();
      final observer = TelemetryRouteObserver(dispatcher: dispatcher);
      final router = createAppRouter(observer: observer);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            mqttConnectionStatusProvider.overrideWith(
              (ref) => Stream.value(MqttConnectionStatus.connected),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Navigator), findsOneWidget);

      router.go('/projetos/42');
      await tester.pumpAndSettle();
      expect(find.textContaining('42'), findsOneWidget);

      router.go('/eventos/ev-99');
      await tester.pumpAndSettle();
      expect(find.textContaining('ev-99'), findsOneWidget);

      router.go(AppRoutes.adminDashboard);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(DsAppBar),
          matching: find.text('Dashboard Analítico'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('tracks SettingsScreen route via TelemetryRouteObserver on push and pop', (
      tester,
    ) async {
      final dispatcher = _RecordingTelemetryDispatcher();
      final observer = TelemetryRouteObserver(dispatcher: dispatcher);
      final router = createAppRouter(observer: observer);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            mqttConnectionStatusProvider.overrideWith(
              (ref) => Stream.value(MqttConnectionStatus.connected),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('appbar_settings_button')));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pop();
      await tester.pumpAndSettle();

      expect(dispatcher.trackedScreens, contains('SettingsScreen'));
    });
  });
}
