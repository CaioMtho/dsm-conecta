import 'package:client/core/design_system/design_system.dart';
import 'package:client/core/navigation/app_routes.dart';
import 'package:client/core/navigation/app_shell.dart';
import 'package:client/core/network/mqtt/mqtt_connection_status.dart';
import 'package:client/core/network/mqtt/mqtt_service.dart';
import 'package:client/features/status/mqtt_status_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildShell({
    required Size size,
    String currentLocation = AppRoutes.home,
    ValueChanged<String>? onNavigate,
    VoidCallback? onOpenPrivacy,
    VoidCallback? onOpenAdmin,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    return ProviderScope(
      overrides: [
        mqttConnectionStatusProvider.overrideWith(
          (ref) => Stream.value(MqttConnectionStatus.connected),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: textScaler),
          child: AppShell(
            title: 'DSM Conecta',
            currentLocation: currentLocation,
            onNavigate: onNavigate ?? (_) {},
            onOpenPrivacy: onOpenPrivacy ?? () {},
            onOpenAdmin: onOpenAdmin ?? () {},
            child: const Center(child: Text('Conteúdo da página')),
          ),
        ),
      ),
    );
  }

  group('AppShell responsive breakpoints', () {
    testWidgets('uses bottom NavigationBar at 400px mobile width and shows MqttStatusIcon', (
      tester,
    ) async {
      String? navigatedTo;
      var privacyOpened = false;
      var adminOpened = false;

      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildShell(
          size: const Size(400, 800),
          onNavigate: (path) => navigatedTo = path,
          onOpenPrivacy: () => privacyOpened = true,
          onOpenAdmin: () => adminOpened = true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byType(MqttStatusIcon), findsOneWidget);

      await tester.tap(find.text('Projetos'));
      await tester.pump();
      expect(navigatedTo, AppRoutes.projects);

      await tester.tap(find.byKey(const Key('appbar_settings_button')));
      await tester.pump();
      expect(privacyOpened, isTrue);

      await tester.tap(find.byKey(const Key('appbar_admin_button')));
      await tester.pump();
      expect(adminOpened, isTrue);
    });

    testWidgets('uses compact NavigationRail at 800px tablet width', (
      tester,
    ) async {
      String? navigatedTo;

      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildShell(
          size: const Size(800, 900),
          currentLocation: AppRoutes.curriculum,
          onNavigate: (path) => navigatedTo = path,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsNothing);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isFalse);

      await tester.tap(find.text('Eventos'));
      await tester.pump();
      expect(navigatedTo, AppRoutes.events);
    });

    testWidgets('uses extended NavigationRail at 1280px desktop width', (
      tester,
    ) async {
      String? navigatedTo;

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildShell(
          size: const Size(1280, 800),
          onNavigate: (path) => navigatedTo = path,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsNothing);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isTrue);

      await tester.tap(find.text('Métricas'));
      await tester.pump();
      expect(navigatedTo, AppRoutes.publicMetrics);
    });

    testWidgets('renders cleanly across all 3 breakpoints under TextScaler 2.0', (
      tester,
    ) async {
      for (final size in const [
        Size(400, 800),
        Size(800, 900),
        Size(1280, 800),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          buildShell(
            size: size,
            textScaler: const TextScaler.linear(2.0),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      tester.view.reset();
    });

    testWidgets('supports keyboard Tab focus and Enter activation on NavigationRail', (
      tester,
    ) async {
      String? navigatedTo;

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildShell(
          size: const Size(1280, 800),
          onNavigate: (path) => navigatedTo = path,
        ),
      );
      await tester.pumpAndSettle();

      // Tab past AppBar actions into the NavigationRail destinations and activate via Enter.
      for (var i = 0; i < 12 && navigatedTo == null; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus;
        final focusedWidget = focused?.context?.widget;
        if (focusedWidget != null &&
            find
                .ancestor(
                  of: find.byWidget(focusedWidget),
                  matching: find.byType(NavigationRail),
                )
                .evaluate()
                .isNotEmpty) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          break;
        }
      }

      expect(navigatedTo, AppRoutes.curriculum);
    });
  });
}
