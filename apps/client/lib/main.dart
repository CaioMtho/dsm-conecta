import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/design_system/design_system.dart';
import 'core/navigation/telemetry_route_observer.dart';
import 'core/network/mqtt/mqtt_service.dart';
import 'core/privacy/consent_state.dart';
import 'core/privacy/privacy_notifier.dart';
import 'core/privacy/privacy_storage.dart';
import 'core/sensors/sensor_providers.dart';
import 'core/telemetry/buffer/telemetry_buffer_storage.dart';
import 'core/telemetry/telemetry_gatekeeper.dart';
import 'features/design_system_gallery/design_system_gallery_screen.dart';
import 'features/privacy/consent_dialog.dart';
import 'features/settings/settings_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Hive.initFlutter();
    await Hive.openBox<Map>(HiveTelemetryBufferStorage.boxName);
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
    final routeObserver = ref.watch(telemetryRouteObserverProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: 'DSM Conecta',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      navigatorObservers: [routeObserver],
      home: const PrivacyGate(child: MyHomePage(title: 'DSM Conecta')),
    );
  }
}

class PrivacyGate extends ConsumerStatefulWidget {
  final Widget child;

  const PrivacyGate({super.key, required this.child});

  @override
  ConsumerState<PrivacyGate> createState() => _PrivacyGateState();
}

class _PrivacyGateState extends ConsumerState<PrivacyGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkConsent();
      ref.read(mqttServiceProvider).connect();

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
    if (consent.status == ConsentStatus.undetermined && mounted) {
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const ConsentDialog(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  int _counter = 0;

  void _incrementCounter() {
    setState(() {
      _counter++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: DsAppBar(
        title: widget.title,
        showConnectivityIndicator: true,
        actions: [
          if (kDebugMode)
            IconButton(
              key: const Key('appbar_ds_gallery_button'),
              icon: const Icon(Icons.palette_outlined),
              tooltip: 'Design System Gallery',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(
                      name: 'DesignSystemGalleryScreen',
                    ),
                    builder: (_) => const DesignSystemGalleryScreen(),
                  ),
                );
              },
            ),
          IconButton(
            key: const Key('appbar_settings_button'),
            icon: const Icon(Icons.settings),
            tooltip: 'Configurações de Privacidade',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: 'SettingsScreen'),
                  builder: (_) => const SettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: AppSpacing.pagePadding,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'DSM Conecta - Cliente Flutter',
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                '$_counter',
                style: theme.textTheme.headlineMedium,
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _incrementCounter,
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ),
    );
  }
}
