import 'package:flutter/material.dart';

import '../theme/app_custom_colors.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';

enum DsBadgeTone { primary, success, warning, info, error, neutral }

class DsBadge extends StatelessWidget {
  final String label;
  final DsBadgeTone tone;
  final IconData? icon;
  final String? semanticLabel;

  const DsBadge({
    super.key,
    required this.label,
    this.tone = DsBadgeTone.neutral,
    this.icon,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;

    final (background, foreground) = switch (tone) {
      DsBadgeTone.primary => (
          colorScheme.primaryContainer,
          colorScheme.onPrimaryContainer,
        ),
      DsBadgeTone.success => (
          customColors.successContainer,
          customColors.onSuccessContainer,
        ),
      DsBadgeTone.warning => (
          customColors.warningContainer,
          customColors.onWarningContainer,
        ),
      DsBadgeTone.info => (
          customColors.infoContainer,
          customColors.onInfoContainer,
        ),
      DsBadgeTone.error => (
          colorScheme.errorContainer,
          colorScheme.onErrorContainer,
        ),
      DsBadgeTone.neutral => (
          customColors.neutralContainer,
          customColors.onNeutralContainer,
        ),
    };

    final badge = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadius.borderFull,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: AppSpacing.xs),
          ],
          Flexible(
            child: Text(
              label,
              softWrap: true,
              style: theme.textTheme.labelMedium?.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );

    if (semanticLabel != null) {
      return Semantics(
        label: semanticLabel,
        excludeSemantics: true,
        child: badge,
      );
    }

    return badge;
  }
}
