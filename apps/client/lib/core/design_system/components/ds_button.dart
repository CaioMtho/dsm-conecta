import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_custom_colors.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';

enum DsButtonVariant { primary, secondary, outlined, text }

enum DsButtonSize { small, medium, large }

class DsButton extends StatefulWidget {
  static const Key focusRingKey = Key('ds_button_focus_ring');

  final String label;
  final VoidCallback? onPressed;
  final DsButtonVariant variant;
  final DsButtonSize size;
  final IconData? icon;
  final bool isLoading;
  final bool isExpanded;
  final bool isDestructive;
  final WidgetStatesController? statesController;
  final String? semanticLabel;

  const DsButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = DsButtonVariant.primary,
    this.size = DsButtonSize.medium,
    this.icon,
    this.isLoading = false,
    this.isExpanded = false,
    this.isDestructive = false,
    this.statesController,
    this.semanticLabel,
  });

  @override
  State<DsButton> createState() => _DsButtonState();
}

class _DsButtonState extends State<DsButton> {
  WidgetStatesController? _internalController;
  bool _isFocused = false;

  WidgetStatesController get _controller =>
      widget.statesController ?? _internalController!;

  @override
  void initState() {
    super.initState();
    if (widget.statesController == null) {
      _internalController = WidgetStatesController();
    }
    _isFocused = _controller.value.contains(WidgetState.focused);
    _controller.addListener(_handleStatesChanged);
  }

  @override
  void didUpdateWidget(covariant DsButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.statesController != widget.statesController) {
      (oldWidget.statesController ?? _internalController)
          ?.removeListener(_handleStatesChanged);
      if (widget.statesController == null) {
        _internalController ??= WidgetStatesController();
      } else {
        _internalController?.dispose();
        _internalController = null;
      }
      _isFocused = _controller.value.contains(WidgetState.focused);
      _controller.addListener(_handleStatesChanged);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handleStatesChanged);
    _internalController?.dispose();
    super.dispose();
  }

  void _handleStatesChanged() {
    final focused = _controller.value.contains(WidgetState.focused);
    if (focused == _isFocused || !mounted) return;
    // Material buttons can mutate WidgetStatesController during build (e.g. disabled).
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isFocused != focused) {
          setState(() => _isFocused = focused);
        }
      });
    } else {
      setState(() => _isFocused = focused);
    }
  }

  double get _minHeight => switch (widget.size) {
        DsButtonSize.small => 40.0,
        DsButtonSize.medium => 48.0,
        DsButtonSize.large => 54.0,
      };

  EdgeInsetsGeometry get _padding => switch (widget.size) {
        DsButtonSize.small => const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
        DsButtonSize.medium => const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
        DsButtonSize.large => const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.md,
          ),
      };

  double get _iconSize => switch (widget.size) {
        DsButtonSize.small => 16.0,
        DsButtonSize.medium => 18.0,
        DsButtonSize.large => 20.0,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;
    final effectiveOnPressed = widget.isLoading ? null : widget.onPressed;
    final accent = widget.isDestructive ? colorScheme.error : colorScheme.primary;
    final onAccent =
        widget.isDestructive ? colorScheme.onError : colorScheme.onPrimary;

    final cursor = WidgetStateProperty.resolveWith<MouseCursor>((states) {
      if (widget.isLoading) {
        return SystemMouseCursors.progress;
      }
      if (states.contains(WidgetState.disabled)) {
        return SystemMouseCursors.forbidden;
      }
      return SystemMouseCursors.click;
    });

    final baseStyle = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(
        Size(widget.isExpanded ? double.infinity : 48, _minHeight),
      ),
      padding: WidgetStatePropertyAll(_padding),
      mouseCursor: cursor,
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: AppRadius.borderMd),
      ),
      tapTargetSize: MaterialTapTargetSize.padded,
    );

    final rawContent = _buildContent(colorScheme);
    final Widget content = widget.semanticLabel != null
        ? Semantics(
            label: widget.isLoading
                ? '${widget.semanticLabel}, carregando'
                : widget.semanticLabel,
            child: ExcludeSemantics(child: rawContent),
          )
        : rawContent;

    final Widget button = switch (widget.variant) {
      DsButtonVariant.primary => FilledButton(
          onPressed: effectiveOnPressed,
          statesController: _controller,
          style: baseStyle.copyWith(
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (widget.isLoading) {
                return accent;
              }
              if (states.contains(WidgetState.disabled)) {
                return colorScheme.onSurface.withValues(alpha: 0.12);
              }
              return accent;
            }),
            foregroundColor: WidgetStateProperty.resolveWith((states) {
              if (widget.isLoading) {
                return onAccent;
              }
              if (states.contains(WidgetState.disabled)) {
                return colorScheme.onSurface.withValues(alpha: 0.38);
              }
              return onAccent;
            }),
            overlayColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.pressed)) {
                return onAccent.withValues(alpha: 0.16);
              }
              if (states.contains(WidgetState.hovered)) {
                return onAccent.withValues(alpha: 0.10);
              }
              if (states.contains(WidgetState.focused)) {
                return onAccent.withValues(alpha: 0.12);
              }
              return null;
            }),
          ),
          child: content,
        ),
      DsButtonVariant.secondary => FilledButton.tonal(
          onPressed: effectiveOnPressed,
          statesController: _controller,
          style: baseStyle.copyWith(
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (widget.isLoading) {
                return widget.isDestructive
                    ? colorScheme.errorContainer
                    : colorScheme.secondaryContainer;
              }
              if (states.contains(WidgetState.disabled)) {
                return colorScheme.onSurface.withValues(alpha: 0.12);
              }
              return widget.isDestructive
                  ? colorScheme.errorContainer
                  : colorScheme.secondaryContainer;
            }),
            foregroundColor: WidgetStateProperty.resolveWith((states) {
              if (widget.isLoading) {
                return widget.isDestructive
                    ? colorScheme.onErrorContainer
                    : colorScheme.onSecondaryContainer;
              }
              if (states.contains(WidgetState.disabled)) {
                return colorScheme.onSurface.withValues(alpha: 0.38);
              }
              return widget.isDestructive
                  ? colorScheme.onErrorContainer
                  : colorScheme.onSecondaryContainer;
            }),
            overlayColor: WidgetStateProperty.resolveWith((states) {
              final fg = widget.isDestructive
                  ? colorScheme.onErrorContainer
                  : colorScheme.onSecondaryContainer;
              if (states.contains(WidgetState.pressed)) {
                return fg.withValues(alpha: 0.14);
              }
              if (states.contains(WidgetState.hovered)) {
                return fg.withValues(alpha: 0.08);
              }
              return null;
            }),
          ),
          child: content,
        ),
      DsButtonVariant.outlined => OutlinedButton(
          onPressed: effectiveOnPressed,
          statesController: _controller,
          style: baseStyle.copyWith(
            foregroundColor: WidgetStateProperty.resolveWith((states) {
              if (widget.isLoading) {
                return accent;
              }
              if (states.contains(WidgetState.disabled)) {
                return colorScheme.onSurface.withValues(alpha: 0.38);
              }
              return accent;
            }),
            side: widget.isDestructive
                ? WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.disabled) &&
                        !widget.isLoading) {
                      return BorderSide(
                        color: colorScheme.onSurface.withValues(alpha: 0.16),
                      );
                    }
                    if (states.contains(WidgetState.focused)) {
                      return BorderSide(color: customColors.focusRing, width: 2);
                    }
                    return BorderSide(color: colorScheme.error);
                  })
                : null,
            overlayColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.pressed)) {
                return accent.withValues(alpha: 0.14);
              }
              if (states.contains(WidgetState.hovered)) {
                return accent.withValues(alpha: 0.08);
              }
              return null;
            }),
          ),
          child: content,
        ),
      DsButtonVariant.text => TextButton(
          onPressed: effectiveOnPressed,
          statesController: _controller,
          style: baseStyle.copyWith(
            foregroundColor: WidgetStateProperty.resolveWith((states) {
              if (widget.isLoading) {
                return accent;
              }
              if (states.contains(WidgetState.disabled)) {
                return colorScheme.onSurface.withValues(alpha: 0.38);
              }
              return accent;
            }),
            overlayColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.pressed)) {
                return accent.withValues(alpha: 0.14);
              }
              if (states.contains(WidgetState.hovered)) {
                return accent.withValues(alpha: 0.08);
              }
              return null;
            }),
          ),
          child: content,
        ),
    };

    return DecoratedBox(
      key: DsButton.focusRingKey,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md + 4),
        border: Border.all(
          color: _isFocused ? customColors.focusRing : Colors.transparent,
          width: 2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: widget.isExpanded
            ? SizedBox(width: double.infinity, child: button)
            : button,
      ),
    );
  }

  Widget _buildContent(ColorScheme colorScheme) {
    final indicatorColor = switch (widget.variant) {
      DsButtonVariant.primary =>
        widget.isDestructive ? colorScheme.onError : colorScheme.onPrimary,
      DsButtonVariant.secondary => widget.isDestructive
          ? colorScheme.onErrorContainer
          : colorScheme.onSecondaryContainer,
      DsButtonVariant.outlined || DsButtonVariant.text =>
        widget.isDestructive ? colorScheme.error : colorScheme.primary,
    };

    return Row(
      mainAxisSize: widget.isExpanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.isLoading) ...[
          SizedBox(
            width: _iconSize,
            height: _iconSize,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: 'Carregando',
              valueColor: AlwaysStoppedAnimation<Color>(indicatorColor),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: _iconSize),
          const SizedBox(width: AppSpacing.sm),
        ],
        Flexible(
          child: Text(
            widget.label,
            textAlign: TextAlign.center,
            softWrap: true,
          ),
        ),
      ],
    );
  }
}
