import 'package:flutter/material.dart';

import '../theme/app_custom_colors.dart';
import '../tokens/app_elevation.dart';
import '../tokens/app_radius.dart';
import '../tokens/app_spacing.dart';
import 'ds_badge.dart';
import 'ds_chip.dart';

enum DsCardVariant { institutional, subject, project }

class DsCard extends StatefulWidget {
  static const Key surfaceKey = Key('ds_card_surface');

  final Widget child;
  final DsCardVariant variant;
  final Color? accentColor;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final String? semanticLabel;

  const DsCard({
    super.key,
    required this.child,
    this.variant = DsCardVariant.institutional,
    this.accentColor,
    this.padding,
    this.onTap,
    this.semanticLabel,
  });

  factory DsCard.institutional({
    Key? key,
    required String title,
    String? subtitle,
    required Widget body,
    Widget? leading,
    Widget? footer,
    VoidCallback? onTap,
    String? semanticLabel,
  }) {
    return DsCard(
      key: key,
      variant: DsCardVariant.institutional,
      onTap: onTap,
      semanticLabel: semanticLabel,
      child: _InstitutionalCardContent(
        title: title,
        subtitle: subtitle,
        body: body,
        leading: leading,
        footer: footer,
      ),
    );
  }

  factory DsCard.subject({
    Key? key,
    required String code,
    required String title,
    required String semesterLabel,
    required String workloadLabel,
    String? description,
    VoidCallback? onTap,
    String? semanticLabel,
  }) {
    return DsCard(
      key: key,
      variant: DsCardVariant.subject,
      onTap: onTap,
      semanticLabel: semanticLabel,
      child: _SubjectCardContent(
        code: code,
        title: title,
        semesterLabel: semesterLabel,
        workloadLabel: workloadLabel,
        description: description,
      ),
    );
  }

  factory DsCard.project({
    Key? key,
    required String title,
    required String summary,
    Widget? media,
    List<String> technologies = const [],
    String? semesterLabel,
    Widget? footer,
    VoidCallback? onTap,
    String? semanticLabel,
  }) {
    return DsCard(
      key: key,
      variant: DsCardVariant.project,
      onTap: onTap,
      semanticLabel: semanticLabel,
      child: _ProjectCardContent(
        title: title,
        summary: summary,
        media: media,
        technologies: technologies,
        semesterLabel: semesterLabel,
        footer: footer,
      ),
    );
  }

  @override
  State<DsCard> createState() => _DsCardState();
}

class _DsCardState extends State<DsCard> {
  bool _isHovered = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;
    final isInteractive = widget.onTap != null;

    final elevation = isInteractive && _isHovered
        ? AppElevation.level2
        : AppElevation.level1;

    final borderSide = _isFocused
        ? BorderSide(color: customColors.focusRing, width: 2)
        : isInteractive && _isHovered
            ? BorderSide(color: colorScheme.primary, width: 1.5)
            : BorderSide(color: colorScheme.outlineVariant);

    final showTopAccent =
        widget.variant == DsCardVariant.subject || widget.accentColor != null;
    final resolvedAccent = widget.accentColor ?? customColors.brandAccent;

    Widget content = Padding(
      padding: widget.padding ?? AppSpacing.cardPadding,
      child: widget.child,
    );

    if (showTopAccent) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 4, color: resolvedAccent),
          content,
        ],
      );
    }

    if (isInteractive) {
      final Widget inkChild = widget.semanticLabel != null
          ? Semantics(
              label: widget.semanticLabel,
              child: ExcludeSemantics(child: content),
            )
          : content;
      content = InkWell(
        onTap: widget.onTap,
        borderRadius: AppRadius.borderMd,
        mouseCursor: SystemMouseCursors.click,
        onHover: (hovered) {
          if (_isHovered != hovered) {
            setState(() => _isHovered = hovered);
          }
        },
        onFocusChange: (focused) {
          if (_isFocused != focused) {
            setState(() => _isFocused = focused);
          }
        },
        hoverColor: colorScheme.primary.withValues(alpha: 0.04),
        focusColor: customColors.focusRing.withValues(alpha: 0.12),
        child: inkChild,
      );
    }

    final surface = Material(
      key: DsCard.surfaceKey,
      color: colorScheme.surfaceContainerLowest,
      elevation: elevation,
      shadowColor: colorScheme.shadow.withValues(alpha: 0.16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.borderMd,
        side: borderSide,
      ),
      child: content,
    );

    if (isInteractive) {
      return Semantics(
        button: true,
        child: surface,
      );
    }

    return surface;
  }
}

class _InstitutionalCardContent extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget body;
  final Widget? leading;
  final Widget? footer;

  const _InstitutionalCardContent({
    required this.title,
    this.subtitle,
    required this.body,
    this.leading,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (leading != null) ...[
              IconTheme(
                data: IconThemeData(color: theme.colorScheme.primary, size: 22),
                child: leading!,
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  if (subtitle != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        body,
        if (footer != null) ...[
          const SizedBox(height: AppSpacing.md),
          footer!,
        ],
      ],
    );
  }
}

class _SubjectCardContent extends StatelessWidget {
  final String code;
  final String title;
  final String semesterLabel;
  final String workloadLabel;
  final String? description;

  const _SubjectCardContent({
    required this.code,
    required this.title,
    required this.semesterLabel,
    required this.workloadLabel,
    this.description,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            DsBadge(label: code, tone: DsBadgeTone.primary),
            DsBadge(label: semesterLabel, tone: DsBadgeTone.neutral),
            DsBadge(
              label: workloadLabel,
              tone: DsBadgeTone.info,
              icon: Icons.schedule,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(title, style: theme.textTheme.titleMedium),
        if (description != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(description!, style: theme.textTheme.bodyMedium),
        ],
      ],
    );
  }
}

class _ProjectCardContent extends StatelessWidget {
  final String title;
  final String summary;
  final Widget? media;
  final List<String> technologies;
  final String? semesterLabel;
  final Widget? footer;

  const _ProjectCardContent({
    required this.title,
    required this.summary,
    this.media,
    required this.technologies,
    this.semesterLabel,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (media != null) ...[
          ClipRRect(borderRadius: AppRadius.borderSm, child: media!),
          const SizedBox(height: AppSpacing.md),
        ],
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            if (semesterLabel != null)
              DsBadge(label: semesterLabel!, tone: DsBadgeTone.primary),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(summary, style: theme.textTheme.bodyMedium),
        if (technologies.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final tech in technologies) DsChip(label: tech),
            ],
          ),
        ],
        if (footer != null) ...[
          const SizedBox(height: AppSpacing.md),
          footer!,
        ],
      ],
    );
  }
}
