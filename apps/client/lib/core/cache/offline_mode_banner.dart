import 'package:flutter/material.dart';

import '../design_system/design_system.dart';

class OfflineModeBanner extends StatelessWidget {
  final DateTime cachedAt;
  final VoidCallback? onRefresh;
  final bool isRefreshing;

  const OfflineModeBanner({
    super.key,
    required this.cachedAt,
    this.onRefresh,
    this.isRefreshing = false,
  });

  String _formatDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mm = local.month.toString().padLeft(2, '0');
    final yyyy = local.year.toString();
    final hh = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$dd/$mm/$yyyy $hh:$min';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final customColors = context.customColors;
    final foreground = customColors.onWarningContainer;

    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: customColors.warningContainer,
          borderRadius: AppRadius.borderMd,
          border: Border.all(color: customColors.warning),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.cloud_off, size: 20, color: foreground),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      'Modo offline • Última sincronização: ${_formatDateTime(cachedAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              if (onRefresh != null)
                DsButton(
                  key: const Key('offline_banner_refresh_button'),
                  label: 'Atualizar',
                  icon: Icons.refresh,
                  variant: DsButtonVariant.secondary,
                  size: DsButtonSize.small,
                  isLoading: isRefreshing,
                  onPressed: onRefresh,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
