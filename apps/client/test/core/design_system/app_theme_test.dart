import 'package:client/core/design_system/theme/app_custom_colors.dart';
import 'package:client/core/design_system/theme/app_theme.dart';
import 'package:client/core/design_system/tokens/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppTheme', () {
    test('light theme configures Material 3, CPS palette and AppCustomColors', () {
      final theme = AppTheme.light();

      expect(theme.useMaterial3, isTrue);
      expect(theme.brightness, Brightness.light);
      expect(theme.colorScheme.primary, AppColors.lightPrimary);
      expect(theme.colorScheme.surface, AppColors.lightSurface);
      expect(theme.extension<AppCustomColors>(), AppCustomColors.light);
      expect(theme.cardTheme.elevation, isNotNull);
      expect(theme.inputDecorationTheme.border, isNotNull);
      expect(theme.filledButtonTheme.style, isNotNull);
      expect(theme.outlinedButtonTheme.style, isNotNull);
      expect(theme.textButtonTheme.style, isNotNull);
      expect(theme.segmentedButtonTheme.style, isNotNull);
    });

    test('dark theme configures Material 3, dark palette and AppCustomColors', () {
      final theme = AppTheme.dark();

      expect(theme.useMaterial3, isTrue);
      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.primary, AppColors.darkPrimary);
      expect(theme.colorScheme.surface, AppColors.darkSurface);
      expect(theme.extension<AppCustomColors>(), AppCustomColors.dark);
    });
  });

  group('AppCustomColors', () {
    test('copyWith overrides specified colors and preserves remaining fields', () {
      const customColor = Color(0xFF005500);
      final updated = AppCustomColors.light.copyWith(
        success: customColor,
        focusRing: AppColors.darkFocusRing,
      );

      expect(updated.success, customColor);
      expect(updated.focusRing, AppColors.darkFocusRing);
      expect(updated.warning, AppCustomColors.light.warning);
      expect(updated.info, AppCustomColors.light.info);
      expect(updated.neutral, AppCustomColors.light.neutral);
      expect(updated.brandAccent, AppCustomColors.light.brandAccent);
    });

    test('lerp interpolates smoothly between light and dark extensions', () {
      final atStart = AppCustomColors.light.lerp(AppCustomColors.dark, 0.0);
      final atMid = AppCustomColors.light.lerp(AppCustomColors.dark, 0.5);
      final atEnd = AppCustomColors.light.lerp(AppCustomColors.dark, 1.0);
      final withNull = AppCustomColors.light.lerp(null, 0.5);

      expect(atStart.success, AppCustomColors.light.success);
      expect(atEnd.success, AppCustomColors.dark.success);
      expect(
        atMid.success,
        Color.lerp(AppCustomColors.light.success, AppCustomColors.dark.success, 0.5),
      );
      expect(
        atMid.focusRing,
        Color.lerp(AppCustomColors.light.focusRing, AppCustomColors.dark.focusRing, 0.5),
      );
      expect(withNull, same(AppCustomColors.light));
    });

    testWidgets(
      'BuildContext.customColors falls back safely when AppTheme is absent',
      (tester) async {
        AppCustomColors? resolvedLight;
        AppCustomColors? resolvedDark;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.light(),
            home: Builder(
              builder: (context) {
                resolvedLight = context.customColors;
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        expect(resolvedLight, AppCustomColors.light);

        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('dark_app'),
            theme: ThemeData.dark(),
            home: Builder(
              builder: (context) {
                resolvedDark = context.customColors;
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        expect(resolvedDark, AppCustomColors.dark);
      },
    );
  });
}
