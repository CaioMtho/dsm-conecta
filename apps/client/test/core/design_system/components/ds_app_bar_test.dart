import 'package:client/core/design_system/components/ds_app_bar.dart';
import 'package:client/core/design_system/theme/app_custom_colors.dart';
import 'package:client/core/design_system/theme/app_theme.dart';
import 'package:client/core/network/mqtt/mqtt_connection_status.dart';
import 'package:client/core/network/mqtt/mqtt_service.dart';
import 'package:client/features/status/mqtt_status_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DsAppBar', () {
    testWidgets('renders title, optional subtitle, actions and brand accent without MQTT by default', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            appBar: DsAppBar(
              title: 'DSM Conecta',
              subtitle: 'FATEC Zona Sul',
              actions: [
                IconButton(
                  key: const Key('custom_action'),
                  onPressed: () {},
                  icon: const Icon(Icons.info_outline),
                ),
              ],
            ),
            body: const SizedBox.shrink(),
          ),
        ),
      );

      expect(find.text('DSM Conecta'), findsOneWidget);
      expect(find.text('FATEC Zona Sul'), findsOneWidget);
      expect(find.byKey(const Key('custom_action')), findsOneWidget);
      expect(find.byType(MqttStatusIcon), findsNothing);

      final accent = tester.widget<Container>(
        find.byKey(DsAppBar.brandAccentKey),
      );
      expect(accent.color, AppCustomColors.light.brandAccent);
    });

    testWidgets('includes MqttStatusIcon when showConnectivityIndicator is true', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mqttConnectionStatusProvider.overrideWith(
              (ref) => Stream.value(MqttConnectionStatus.connected),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              appBar: DsAppBar(
                title: 'DSM Conecta',
                showConnectivityIndicator: true,
              ),
              body: SizedBox.shrink(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(MqttStatusIcon), findsOneWidget);
    });
  });
}
