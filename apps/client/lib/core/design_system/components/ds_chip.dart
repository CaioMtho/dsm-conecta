import 'package:flutter/material.dart';

import '../theme/app_custom_colors.dart';
import '../tokens/app_radius.dart';

class DsChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final VoidCallback? onPressed;
  final String? semanticLabel;

  const DsChip({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onSelected,
    this.onPressed,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;

    final side = WidgetStateBorderSide.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return BorderSide(color: customColors.focusRing, width: 2);
      }
      if (states.contains(WidgetState.selected)) {
        return BorderSide(color: colorScheme.primary, width: 1.5);
      }
      if (states.contains(WidgetState.hovered)) {
        return BorderSide(color: colorScheme.primary);
      }
      return BorderSide(color: colorScheme.outlineVariant);
    });

    final shape = RoundedRectangleBorder(borderRadius: AppRadius.borderFull);
    final rawLabel = Text(label, softWrap: true);
    final isInteractive = onSelected != null || onPressed != null;
    final Widget labelWidget = isInteractive && semanticLabel != null
        ? Semantics(
            label: semanticLabel,
            child: ExcludeSemantics(child: rawLabel),
          )
        : rawLabel;

    final Widget? rawAvatar = icon != null
        ? Icon(
            icon,
            size: 16,
            color: selected
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
          )
        : null;
    final Widget? avatar = rawAvatar != null && isInteractive && semanticLabel != null
        ? ExcludeSemantics(child: rawAvatar)
        : rawAvatar;

    if (onSelected != null) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: FilterChip(
          avatar: avatar,
          label: labelWidget,
          selected: selected,
          onSelected: onSelected,
          shape: shape,
          side: side,
          showCheckmark: false,
          materialTapTargetSize: MaterialTapTargetSize.padded,
        ),
      );
    }

    if (onPressed != null) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: ActionChip(
          avatar: avatar,
          label: labelWidget,
          onPressed: onPressed,
          shape: shape,
          side: side,
          materialTapTargetSize: MaterialTapTargetSize.padded,
        ),
      );
    }

    final chip = Chip(
      avatar: avatar,
      label: labelWidget,
      shape: shape,
      side: BorderSide(color: colorScheme.outlineVariant),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );

    if (semanticLabel != null) {
      return Semantics(
        label: semanticLabel,
        excludeSemantics: true,
        child: chip,
      );
    }

    return chip;
  }
}
