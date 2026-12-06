import 'package:flutter/material.dart';

abstract final class AppColors {
  static const Color lightPrimary = Color(0xFFB20000);
  static const Color lightOnPrimary = Color(0xFFFFFFFF);
  static const Color lightPrimaryContainer = Color(0xFFFDE8E8);
  static const Color lightOnPrimaryContainer = Color(0xFF6E0000);

  static const Color lightSecondary = Color(0xFF2B3440);
  static const Color lightOnSecondary = Color(0xFFFFFFFF);
  static const Color lightSecondaryContainer = Color(0xFFE2E8F0);
  static const Color lightOnSecondaryContainer = Color(0xFF161C24);

  static const Color lightTertiary = Color(0xFF0F5C6E);
  static const Color lightOnTertiary = Color(0xFFFFFFFF);
  static const Color lightTertiaryContainer = Color(0xFFD6F0F5);
  static const Color lightOnTertiaryContainer = Color(0xFF063540);

  static const Color lightSurface = Color(0xFFF7F8FA);
  static const Color lightSurfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color lightSurfaceContainerLow = Color(0xFFF1F3F6);
  static const Color lightSurfaceContainer = Color(0xFFEAECEF);
  static const Color lightSurfaceContainerHigh = Color(0xFFE2E5EA);
  static const Color lightSurfaceContainerHighest = Color(0xFFD9DEE5);
  static const Color lightOnSurface = Color(0xFF181C20);
  static const Color lightOnSurfaceVariant = Color(0xFF495057);

  static const Color lightOutline = Color(0xFF6C757D);
  static const Color lightOutlineVariant = Color(0xFFCBD2D9);
  static const Color lightShadow = Color(0xFF000000);
  static const Color lightScrim = Color(0xFF000000);

  static const Color lightError = Color(0xFFBA1A1A);
  static const Color lightOnError = Color(0xFFFFFFFF);
  static const Color lightErrorContainer = Color(0xFFFFDAD6);
  static const Color lightOnErrorContainer = Color(0xFF690005);

  static const Color lightSuccess = Color(0xFF146C2E);
  static const Color lightOnSuccess = Color(0xFFFFFFFF);
  static const Color lightSuccessContainer = Color(0xFFDDF3E4);
  static const Color lightOnSuccessContainer = Color(0xFF0A3D19);

  static const Color lightWarning = Color(0xFF945600);
  static const Color lightOnWarning = Color(0xFFFFFFFF);
  static const Color lightWarningContainer = Color(0xFFFFF1D6);
  static const Color lightOnWarningContainer = Color(0xFF4D2B00);

  static const Color lightInfo = Color(0xFF0B57A4);
  static const Color lightOnInfo = Color(0xFFFFFFFF);
  static const Color lightInfoContainer = Color(0xFFDCEEFF);
  static const Color lightOnInfoContainer = Color(0xFF06315E);

  static const Color lightNeutral = Color(0xFF525B66);
  static const Color lightOnNeutral = Color(0xFFFFFFFF);
  static const Color lightNeutralContainer = Color(0xFFE6E9ED);
  static const Color lightOnNeutralContainer = Color(0xFF232930);

  static const Color lightBrandAccent = Color(0xFFB20000);
  static const Color lightFocusRing = Color(0xFF0F5C6E);

  static const Color darkPrimary = Color(0xFFFF8A80);
  static const Color darkOnPrimary = Color(0xFF5C0000);
  static const Color darkPrimaryContainer = Color(0xFF8C0000);
  static const Color darkOnPrimaryContainer = Color(0xFFFFECEB);

  static const Color darkSecondary = Color(0xFFB8C4D4);
  static const Color darkOnSecondary = Color(0xFF1D2630);
  static const Color darkSecondaryContainer = Color(0xFF34404E);
  static const Color darkOnSecondaryContainer = Color(0xFFE4ECF5);

  static const Color darkTertiary = Color(0xFF7CD4E6);
  static const Color darkOnTertiary = Color(0xFF003642);
  static const Color darkTertiaryContainer = Color(0xFF0A4B5A);
  static const Color darkOnTertiaryContainer = Color(0xFFD6F3F9);

  static const Color darkSurface = Color(0xFF12161A);
  static const Color darkSurfaceContainerLowest = Color(0xFF0D1013);
  static const Color darkSurfaceContainerLow = Color(0xFF181D23);
  static const Color darkSurfaceContainer = Color(0xFF1E242B);
  static const Color darkSurfaceContainerHigh = Color(0xFF262E37);
  static const Color darkSurfaceContainerHighest = Color(0xFF2F3843);
  static const Color darkOnSurface = Color(0xFFEFF2F5);
  static const Color darkOnSurfaceVariant = Color(0xFFB6C0CC);

  static const Color darkOutline = Color(0xFF8C97A4);
  static const Color darkOutlineVariant = Color(0xFF3B444F);
  static const Color darkShadow = Color(0xFF000000);
  static const Color darkScrim = Color(0xFF000000);

  static const Color darkError = Color(0xFFFFB4AB);
  static const Color darkOnError = Color(0xFF690005);
  static const Color darkErrorContainer = Color(0xFF93000A);
  static const Color darkOnErrorContainer = Color(0xFFFFDAD6);

  static const Color darkSuccess = Color(0xFF6DD58C);
  static const Color darkOnSuccess = Color(0xFF003915);
  static const Color darkSuccessContainer = Color(0xFF0F5223);
  static const Color darkOnSuccessContainer = Color(0xFFDDF3E4);

  static const Color darkWarning = Color(0xFFFFB951);
  static const Color darkOnWarning = Color(0xFF452600);
  static const Color darkWarningContainer = Color(0xFF663B00);
  static const Color darkOnWarningContainer = Color(0xFFFFF1D6);

  static const Color darkInfo = Color(0xFF8EC5FF);
  static const Color darkOnInfo = Color(0xFF003060);
  static const Color darkInfoContainer = Color(0xFF084480);
  static const Color darkOnInfoContainer = Color(0xFFDCEEFF);

  static const Color darkNeutral = Color(0xFFADB7C2);
  static const Color darkOnNeutral = Color(0xFF1E242B);
  static const Color darkNeutralContainer = Color(0xFF343D47);
  static const Color darkOnNeutralContainer = Color(0xFFE6EBF0);

  static const Color darkBrandAccent = Color(0xFFFF5252);
  static const Color darkFocusRing = Color(0xFF7CD4E6);

  static const ColorScheme lightColorScheme = ColorScheme.light(
    primary: lightPrimary,
    onPrimary: lightOnPrimary,
    primaryContainer: lightPrimaryContainer,
    onPrimaryContainer: lightOnPrimaryContainer,
    secondary: lightSecondary,
    onSecondary: lightOnSecondary,
    secondaryContainer: lightSecondaryContainer,
    onSecondaryContainer: lightOnSecondaryContainer,
    tertiary: lightTertiary,
    onTertiary: lightOnTertiary,
    tertiaryContainer: lightTertiaryContainer,
    onTertiaryContainer: lightOnTertiaryContainer,
    error: lightError,
    onError: lightOnError,
    errorContainer: lightErrorContainer,
    onErrorContainer: lightOnErrorContainer,
    surface: lightSurface,
    onSurface: lightOnSurface,
    onSurfaceVariant: lightOnSurfaceVariant,
    surfaceContainerLowest: lightSurfaceContainerLowest,
    surfaceContainerLow: lightSurfaceContainerLow,
    surfaceContainer: lightSurfaceContainer,
    surfaceContainerHigh: lightSurfaceContainerHigh,
    surfaceContainerHighest: lightSurfaceContainerHighest,
    outline: lightOutline,
    outlineVariant: lightOutlineVariant,
    shadow: lightShadow,
    scrim: lightScrim,
    inverseSurface: darkSurfaceContainer,
    onInverseSurface: darkOnSurface,
    inversePrimary: darkPrimary,
  );

  static const ColorScheme darkColorScheme = ColorScheme.dark(
    primary: darkPrimary,
    onPrimary: darkOnPrimary,
    primaryContainer: darkPrimaryContainer,
    onPrimaryContainer: darkOnPrimaryContainer,
    secondary: darkSecondary,
    onSecondary: darkOnSecondary,
    secondaryContainer: darkSecondaryContainer,
    onSecondaryContainer: darkOnSecondaryContainer,
    tertiary: darkTertiary,
    onTertiary: darkOnTertiary,
    tertiaryContainer: darkTertiaryContainer,
    onTertiaryContainer: darkOnTertiaryContainer,
    error: darkError,
    onError: darkOnError,
    errorContainer: darkErrorContainer,
    onErrorContainer: darkOnErrorContainer,
    surface: darkSurface,
    onSurface: darkOnSurface,
    onSurfaceVariant: darkOnSurfaceVariant,
    surfaceContainerLowest: darkSurfaceContainerLowest,
    surfaceContainerLow: darkSurfaceContainerLow,
    surfaceContainer: darkSurfaceContainer,
    surfaceContainerHigh: darkSurfaceContainerHigh,
    surfaceContainerHighest: darkSurfaceContainerHighest,
    outline: darkOutline,
    outlineVariant: darkOutlineVariant,
    shadow: darkShadow,
    scrim: darkScrim,
    inverseSurface: lightSurfaceContainerLowest,
    onInverseSurface: lightOnSurface,
    inversePrimary: lightPrimary,
  );
}
