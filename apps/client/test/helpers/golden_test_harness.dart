import 'dart:async';

import 'package:client/core/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

enum GoldenViewport {
  mobile('mobile', Size(390, 844)),
  tablet('tablet', Size(768, 1024)),
  desktop('desktop', Size(1280, 800));

  const GoldenViewport(this.label, this.size);

  final String label;
  final Size size;
}

ThemeData buildGoldenTheme(
  Brightness brightness, {
  TargetPlatform platform = TargetPlatform.android,
}) {
  final base =
      brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light();
  return base.copyWith(platform: platform);
}

Future<void> pumpGoldenWidget(
  WidgetTester tester, {
  required Widget child,
  GoldenViewport viewport = GoldenViewport.mobile,
  Brightness brightness = Brightness.light,
  ThemeData? theme,
  List<Override> providerOverrides = const [],
  bool wrapInScaffold = false,
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = viewport.size;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final resolvedTheme = theme ?? buildGoldenTheme(brightness);
  final home = wrapInScaffold ? Scaffold(body: child) : child;

  await tester.pumpWidget(
    ProviderScope(
      overrides: providerOverrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: resolvedTheme,
        home: home,
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> expectGoldenMatch(
  WidgetTester tester, {
  required String goldenName,
  GoldenViewport viewport = GoldenViewport.mobile,
  Brightness brightness = Brightness.light,
  Finder? finder,
  String goldenDirectory = 'goldens',
}) async {
  final target = finder ?? find.byType(MaterialApp);
  final filePath =
      '$goldenDirectory/${goldenName}_${viewport.label}_${brightness.name}.png';
  await expectLater(target, matchesGoldenFile(filePath));
}

void testGoldenMatrix({
  required String description,
  required String goldenName,
  required WidgetBuilder builder,
  List<GoldenViewport> viewports = GoldenViewport.values,
  List<Brightness> brightnesses = Brightness.values,
  ThemeData Function(Brightness)? themeBuilder,
  FutureOr<List<Override>> Function()? overridesBuilder,
  Finder Function()? finderBuilder,
  Future<void> Function(WidgetTester)? afterPump,
  bool wrapInScaffold = false,
  bool settle = true,
  String goldenDirectory = 'goldens',
}) {
  for (final viewport in viewports) {
    for (final brightness in brightnesses) {
      testWidgets('$description [${viewport.label}, ${brightness.name}]', (
        tester,
      ) async {
        final overrides =
            overridesBuilder != null ? await overridesBuilder() : <Override>[];

        await pumpGoldenWidget(
          tester,
          viewport: viewport,
          brightness: brightness,
          theme: themeBuilder?.call(brightness),
          providerOverrides: overrides,
          wrapInScaffold: wrapInScaffold,
          settle: settle,
          child: Builder(builder: builder),
        );

        if (afterPump != null) {
          await afterPump(tester);
        }

        await expectGoldenMatch(
          tester,
          goldenName: goldenName,
          viewport: viewport,
          brightness: brightness,
          finder: finderBuilder?.call(),
          goldenDirectory: goldenDirectory,
        );
      });
    }
  }
}
