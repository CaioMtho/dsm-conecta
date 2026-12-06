import 'dart:math' as math;

import 'package:client/core/design_system/tokens/app_colors.dart';
import 'package:client/core/design_system/tokens/app_elevation.dart';
import 'package:client/core/design_system/tokens/app_radius.dart';
import 'package:client/core/design_system/tokens/app_spacing.dart';
import 'package:client/core/design_system/tokens/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double wcagContrastRatio(Color foreground, Color background) {
  final l1 = foreground.computeLuminance();
  final l2 = background.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('AppColors WCAG 2.1 AA contrast', () {
    void expectSchemePassesWcag({
      required String label,
      required ColorScheme scheme,
      required Color success,
      required Color onSuccess,
      required Color successContainer,
      required Color onSuccessContainer,
      required Color warning,
      required Color onWarning,
      required Color warningContainer,
      required Color onWarningContainer,
      required Color info,
      required Color onInfo,
      required Color infoContainer,
      required Color onInfoContainer,
      required Color neutral,
      required Color onNeutral,
      required Color neutralContainer,
      required Color onNeutralContainer,
      required Color brandAccent,
      required Color focusRing,
    }) {
      final textPairs = <(String, Color, Color)>[
        ('primary/onPrimary', scheme.onPrimary, scheme.primary),
        (
          'primaryContainer/onPrimaryContainer',
          scheme.onPrimaryContainer,
          scheme.primaryContainer,
        ),
        ('secondary/onSecondary', scheme.onSecondary, scheme.secondary),
        (
          'secondaryContainer/onSecondaryContainer',
          scheme.onSecondaryContainer,
          scheme.secondaryContainer,
        ),
        ('tertiary/onTertiary', scheme.onTertiary, scheme.tertiary),
        (
          'tertiaryContainer/onTertiaryContainer',
          scheme.onTertiaryContainer,
          scheme.tertiaryContainer,
        ),
        ('surface/onSurface', scheme.onSurface, scheme.surface),
        (
          'surface/onSurfaceVariant',
          scheme.onSurfaceVariant,
          scheme.surface,
        ),
        ('surface/primary', scheme.primary, scheme.surface),
        (
          'surfaceContainerLowest/onSurface',
          scheme.onSurface,
          scheme.surfaceContainerLowest,
        ),
        (
          'surfaceContainer/onSurface',
          scheme.onSurface,
          scheme.surfaceContainer,
        ),
        ('error/onError', scheme.onError, scheme.error),
        (
          'errorContainer/onErrorContainer',
          scheme.onErrorContainer,
          scheme.errorContainer,
        ),
        ('surface/error', scheme.error, scheme.surface),
        ('success/onSuccess', onSuccess, success),
        (
          'successContainer/onSuccessContainer',
          onSuccessContainer,
          successContainer,
        ),
        ('surface/success', success, scheme.surface),
        ('warning/onWarning', onWarning, warning),
        (
          'warningContainer/onWarningContainer',
          onWarningContainer,
          warningContainer,
        ),
        ('surface/warning', warning, scheme.surface),
        ('info/onInfo', onInfo, info),
        ('infoContainer/onInfoContainer', onInfoContainer, infoContainer),
        ('surface/info', info, scheme.surface),
        ('neutral/onNeutral', onNeutral, neutral),
        (
          'neutralContainer/onNeutralContainer',
          onNeutralContainer,
          neutralContainer,
        ),
        ('surface/neutral', neutral, scheme.surface),
        ('surface/brandAccent', brandAccent, scheme.surface),
        ('surface/focusRing', focusRing, scheme.surface),
      ];

      for (final (name, fg, bg) in textPairs) {
        final ratio = wcagContrastRatio(fg, bg);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '$label pair $name contrast $ratio < 4.5:1',
        );
      }

      expect(
        wcagContrastRatio(scheme.outline, scheme.surface),
        greaterThanOrEqualTo(3.0),
        reason: '$label outline on surface must be >= 3.0:1',
      );
      expect(
        wcagContrastRatio(brandAccent, scheme.surfaceContainer),
        greaterThanOrEqualTo(4.5),
        reason: '$label brandAccent on surfaceContainer must be >= 4.5:1',
      );
      expect(
        wcagContrastRatio(focusRing, scheme.surfaceContainer),
        greaterThanOrEqualTo(4.5),
        reason: '$label focusRing on surfaceContainer must be >= 4.5:1',
      );
    }

    test('light palette satisfies WCAG 2.1 AA for all text and UI pairs', () {
      expect(AppColors.lightColorScheme.brightness, Brightness.light);
      expect(AppColors.lightColorScheme.primary, const Color(0xFFB20000));
      expectSchemePassesWcag(
        label: 'Light',
        scheme: AppColors.lightColorScheme,
        success: AppColors.lightSuccess,
        onSuccess: AppColors.lightOnSuccess,
        successContainer: AppColors.lightSuccessContainer,
        onSuccessContainer: AppColors.lightOnSuccessContainer,
        warning: AppColors.lightWarning,
        onWarning: AppColors.lightOnWarning,
        warningContainer: AppColors.lightWarningContainer,
        onWarningContainer: AppColors.lightOnWarningContainer,
        info: AppColors.lightInfo,
        onInfo: AppColors.lightOnInfo,
        infoContainer: AppColors.lightInfoContainer,
        onInfoContainer: AppColors.lightOnInfoContainer,
        neutral: AppColors.lightNeutral,
        onNeutral: AppColors.lightOnNeutral,
        neutralContainer: AppColors.lightNeutralContainer,
        onNeutralContainer: AppColors.lightOnNeutralContainer,
        brandAccent: AppColors.lightBrandAccent,
        focusRing: AppColors.lightFocusRing,
      );
    });

    test('dark palette satisfies WCAG 2.1 AA for all text and UI pairs', () {
      expect(AppColors.darkColorScheme.brightness, Brightness.dark);
      expect(AppColors.darkColorScheme.primary, const Color(0xFFFF8A80));
      expectSchemePassesWcag(
        label: 'Dark',
        scheme: AppColors.darkColorScheme,
        success: AppColors.darkSuccess,
        onSuccess: AppColors.darkOnSuccess,
        successContainer: AppColors.darkSuccessContainer,
        onSuccessContainer: AppColors.darkOnSuccessContainer,
        warning: AppColors.darkWarning,
        onWarning: AppColors.darkOnWarning,
        warningContainer: AppColors.darkWarningContainer,
        onWarningContainer: AppColors.darkOnWarningContainer,
        info: AppColors.darkInfo,
        onInfo: AppColors.darkOnInfo,
        infoContainer: AppColors.darkInfoContainer,
        onInfoContainer: AppColors.darkOnInfoContainer,
        neutral: AppColors.darkNeutral,
        onNeutral: AppColors.darkOnNeutral,
        neutralContainer: AppColors.darkNeutralContainer,
        onNeutralContainer: AppColors.darkOnNeutralContainer,
        brandAccent: AppColors.darkBrandAccent,
        focusRing: AppColors.darkFocusRing,
      );
    });
  });

  group('Geometry and Typography tokens', () {
    test('AppSpacing matches 4px/8px grid', () {
      expect(AppSpacing.xs, 4.0);
      expect(AppSpacing.sm, 8.0);
      expect(AppSpacing.md, 16.0);
      expect(AppSpacing.lg, 24.0);
      expect(AppSpacing.xl, 32.0);
      expect(AppSpacing.xxl, 48.0);
      expect(AppSpacing.pagePadding, const EdgeInsets.all(16.0));
      expect(AppSpacing.cardPadding, const EdgeInsets.all(16.0));
    });

    test('AppRadius matches standard radii and BorderRadius helpers', () {
      expect(AppRadius.none, 0.0);
      expect(AppRadius.xs, 4.0);
      expect(AppRadius.sm, 8.0);
      expect(AppRadius.md, 12.0);
      expect(AppRadius.lg, 16.0);
      expect(AppRadius.xl, 24.0);
      expect(AppRadius.full, 999.0);
      expect(AppRadius.borderMd, BorderRadius.circular(12.0));
      expect(AppRadius.borderFull, BorderRadius.circular(999.0));
    });

    test('AppElevation matches Material 3 levels', () {
      expect(AppElevation.level0, 0.0);
      expect(AppElevation.level1, 1.0);
      expect(AppElevation.level2, 3.0);
      expect(AppElevation.level3, 6.0);
      expect(AppElevation.level4, 8.0);
    });

    test('AppTypography defines all 15 scalable M3 text styles with system font', () {
      final textTheme = AppTypography.buildTextTheme(AppColors.lightColorScheme);
      final styles = <TextStyle?>[
        textTheme.displayLarge,
        textTheme.displayMedium,
        textTheme.displaySmall,
        textTheme.headlineLarge,
        textTheme.headlineMedium,
        textTheme.headlineSmall,
        textTheme.titleLarge,
        textTheme.titleMedium,
        textTheme.titleSmall,
        textTheme.bodyLarge,
        textTheme.bodyMedium,
        textTheme.bodySmall,
        textTheme.labelLarge,
        textTheme.labelMedium,
        textTheme.labelSmall,
      ];

      for (final style in styles) {
        expect(style, isNotNull);
        expect(style!.fontFamily, isNull);
        expect(style.fontSize, isNotNull);
        expect(style.height, isNotNull);
      }

      expect(textTheme.displayLarge!.fontSize, greaterThan(textTheme.displayMedium!.fontSize!));
      expect(textTheme.displayMedium!.fontSize, greaterThan(textTheme.displaySmall!.fontSize!));
      expect(textTheme.headlineLarge!.fontSize, greaterThan(textTheme.headlineMedium!.fontSize!));
      expect(textTheme.headlineMedium!.fontSize, greaterThan(textTheme.headlineSmall!.fontSize!));
      expect(textTheme.titleLarge!.fontSize, greaterThan(textTheme.titleMedium!.fontSize!));
      expect(textTheme.titleMedium!.fontSize, greaterThan(textTheme.titleSmall!.fontSize!));
      expect(textTheme.bodyLarge!.fontSize, greaterThan(textTheme.bodyMedium!.fontSize!));
      expect(textTheme.bodyMedium!.fontSize, greaterThan(textTheme.bodySmall!.fontSize!));
      expect(textTheme.labelLarge!.fontSize, greaterThan(textTheme.labelMedium!.fontSize!));
      expect(textTheme.labelMedium!.fontSize, greaterThan(textTheme.labelSmall!.fontSize!));
    });
  });
}
