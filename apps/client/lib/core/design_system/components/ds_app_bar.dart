import 'package:flutter/material.dart';

import '../../../features/status/mqtt_status_icon.dart';
import '../theme/app_custom_colors.dart';

class DsAppBar extends StatelessWidget implements PreferredSizeWidget {
  static const Key brandAccentKey = Key('ds_app_bar_brand_accent');
  static const double _accentHeight = 3.0;

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget>? actions;
  final bool showConnectivityIndicator;
  final bool centerTitle;

  const DsAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions,
    this.showConnectivityIndicator = false,
    this.centerTitle = false,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + _accentHeight);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final customColors = context.customColors;

    final resolvedActions = <Widget>[
      if (showConnectivityIndicator) const MqttStatusIcon(),
      ...?actions,
    ];

    return AppBar(
      leading: leading,
      centerTitle: centerTitle,
      title: subtitle == null
          ? Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: centerTitle
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
      actions: resolvedActions.isEmpty ? null : resolvedActions,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(_accentHeight),
        child: Container(
          key: DsAppBar.brandAccentKey,
          height: _accentHeight,
          color: customColors.brandAccent,
        ),
      ),
    );
  }
}
