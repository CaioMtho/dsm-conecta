import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/network/api/api_exceptions.dart';
import '../../../../core/share/share_service.dart';
import '../../../../core/telemetry/telemetry_dispatcher.dart';

String formatLocalDateTime(DateTime dateTime) {
  final local = dateTime.toLocal();
  final dd = local.day.toString().padLeft(2, '0');
  final mm = local.month.toString().padLeft(2, '0');
  final yyyy = local.year.toString().padLeft(4, '0');
  final hh = local.hour.toString().padLeft(2, '0');
  final min = local.minute.toString().padLeft(2, '0');
  return '$dd/$mm/$yyyy $hh:$min';
}

String formatLocalDateRange(DateTime startsAt, DateTime? endsAt) {
  final startLocal = startsAt.toLocal();
  final startFormatted = formatLocalDateTime(startLocal);
  if (endsAt == null) {
    return startFormatted;
  }
  final endLocal = endsAt.toLocal();
  final sameDay = startLocal.year == endLocal.year &&
      startLocal.month == endLocal.month &&
      startLocal.day == endLocal.day;
  if (sameDay) {
    final endHh = endLocal.hour.toString().padLeft(2, '0');
    final endMin = endLocal.minute.toString().padLeft(2, '0');
    return '$startFormatted – $endHh:$endMin';
  }
  return '$startFormatted – ${formatLocalDateTime(endLocal)}';
}

String friendlyPublicErrorMessage(Object error) {
  if (error is NetworkOfflineException) {
    return 'Sem conexão com a internet e não há cópia em cache para esta seção.';
  }
  if (error is NotFoundException) {
    return 'O conteúdo solicitado não foi encontrado.';
  }
  if (error is ApiException) {
    return error.message;
  }
  return 'Não foi possível carregar este conteúdo agora. Tente novamente.';
}

Future<ShareOutcome> sharePublicContent({
  required WidgetRef ref,
  required BuildContext context,
  required String contentType,
  String? contentId,
  required String text,
  String? subject,
}) async {
  final shareService = ref.read(shareServiceProvider);
  TelemetryDispatcher? dispatcher;
  try {
    dispatcher = ref.read(telemetryDispatcherProvider);
  } catch (_) {
    // Sharing must succeed even if telemetry providers are unavailable.
  }
  final outcome = await shareService.shareText(
    text: text,
    subject: subject,
    context: context,
  );
  if (dispatcher != null) {
    try {
      await dispatcher.dispatchShareInteraction(
        contentType: contentType,
        contentId: contentId,
        outcome: outcome.name,
      );
    } catch (_) {
      // Sharing must succeed even if telemetry transport is unavailable.
    }
  }
  return outcome;
}

class PublicPageFrame extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final Future<void> Function()? onRefresh;

  const PublicPageFrame({
    super.key,
    required this.child,
    this.maxWidth = 1120,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final scrollable = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: AppSpacing.pagePadding,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      ),
    );

    if (onRefresh != null) {
      return RefreshIndicator(
        onRefresh: onRefresh!,
        child: scrollable,
      );
    }

    return scrollable;
  }
}

class PublicLoadingView extends StatelessWidget {
  final String message;

  const PublicLoadingView({
    super.key,
    this.message = 'Carregando informações do curso...',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: AppSpacing.pagePadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(semanticsLabel: 'Carregando'),
            const SizedBox(height: AppSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class PublicEmptyView extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;
  final Widget? action;

  const PublicEmptyView({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: DsCard.institutional(
          title: title,
          leading: Icon(icon),
          body: Text(message, style: theme.textTheme.bodyMedium),
          footer: action,
        ),
      ),
    );
  }
}

class PublicErrorView extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  final String title;

  const PublicErrorView({
    super.key,
    required this.error,
    required this.onRetry,
    this.title = 'Não foi possível carregar o conteúdo',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isOffline = error is NetworkOfflineException;
    return Center(
      child: SingleChildScrollView(
        padding: AppSpacing.pagePadding,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: DsCard.institutional(
            title: title,
            leading: Icon(
              isOffline ? Icons.cloud_off : Icons.error_outline,
              color: theme.colorScheme.error,
            ),
            body: Text(
              friendlyPublicErrorMessage(error),
              style: theme.textTheme.bodyMedium,
            ),
            footer: DsButton(
              label: 'Tentar novamente',
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
          ),
        ),
      ),
    );
  }
}

class PublicNetworkImage extends StatelessWidget {
  final String? imageUrl;
  final String semanticLabel;
  final double? height;
  final double? width;
  final IconData fallbackIcon;
  final BoxFit fit;

  const PublicNetworkImage({
    super.key,
    required this.imageUrl,
    required this.semanticLabel,
    this.height,
    this.width,
    this.fallbackIcon = Icons.image_outlined,
    this.fit = BoxFit.cover,
  });

  Widget _buildPlaceholder(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final minDim = (height != null && width != null)
        ? (height! < width! ? height! : width!)
        : height ?? width ?? 120.0;
    final iconSize = minDim <= 64 ? 22.0 : 40.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: AppRadius.borderSm,
      ),
      child: SizedBox(
        width: width ?? double.infinity,
        height: height,
        child: Center(
          child: Icon(
            fallbackIcon,
            size: iconSize,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final normalized = imageUrl?.trim();
    if (normalized == null || normalized.isEmpty) {
      return Semantics(
        image: true,
        label: semanticLabel,
        child: _buildPlaceholder(context),
      );
    }

    return Semantics(
      image: true,
      label: semanticLabel,
      child: ClipRRect(
        borderRadius: AppRadius.borderSm,
        child: Image.network(
          normalized,
          width: width ?? double.infinity,
          height: height,
          fit: fit,
          errorBuilder: (context, error, stackTrace) =>
              _buildPlaceholder(context),
        ),
      ),
    );
  }
}
