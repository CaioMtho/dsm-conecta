import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/cache/content_cache_storage.dart';
import 'core/design_system/design_system.dart';
import 'core/navigation/app_router.dart';
import 'core/network/mqtt/mqtt_service.dart';
import 'core/privacy/consent_state.dart';
import 'core/privacy/privacy_notifier.dart';
import 'core/privacy/privacy_storage.dart';
import 'core/sensors/sensor_providers.dart';
import 'core/telemetry/buffer/telemetry_buffer_storage.dart';
import 'core/telemetry/telemetry_gatekeeper.dart';
import 'features/admin/auth/auth_notifier.dart';
import 'features/privacy/consent_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Hive.initFlutter();
    await Hive.openBox<Map<dynamic, dynamic>>(
      HiveTelemetryBufferStorage.boxName,
    );
    await Hive.openBox<Map<dynamic, dynamic>>(ContentCacheStorage.boxName);
  } catch (_) {}
  final sharedPreferences = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sharedPreferences),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final navigatorKey = ref.watch(rootNavigatorKeyProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'DSM Conecta',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) => PrivacyGate(
        navigatorKey: navigatorKey,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}

class PrivacyGate extends ConsumerStatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState>? navigatorKey;

  const PrivacyGate({
    super.key,
    required this.child,
    this.navigatorKey,
  });

  @override
  ConsumerState<PrivacyGate> createState() => _PrivacyGateState();
}

class _PrivacyGateState extends ConsumerState<PrivacyGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkConsent();
      unawaited(ref.read(authNotifierProvider.notifier).restoreSession());
      unawaited(ref.read(mqttServiceProvider).connect());

      final coordinator = ref.read(sensorCollectionCoordinatorProvider);
      coordinator.attach();
      coordinator.setConsent(
        granted: ref.read(telemetryGatekeeperProvider).canCollectSensors(),
      );
    });

    ref.listenManual<ConsentState>(privacyNotifierProvider, (_, _) {
      ref.read(sensorCollectionCoordinatorProvider).setConsent(
            granted: ref.read(telemetryGatekeeperProvider).canCollectSensors(),
          );
    });
  }

  void _checkConsent() {
    final consent = ref.read(privacyNotifierProvider);
    final dialogContext = widget.navigatorKey?.currentContext ?? context;
    if (consent.status == ConsentStatus.undetermined &&
        mounted &&
        dialogContext.mounted) {
      unawaited(
        showDialog<void>(
          context: dialogContext,
          barrierDismissible: false,
          builder: (_) => const ConsentDialog(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
