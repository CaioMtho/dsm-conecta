import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../design_system/design_system.dart';
import 'app_routes.dart';

class AppNavDestination {
  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool showInMobileBar;

  const AppNavDestination({
    required this.path,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.showInMobileBar = false,
  });
}

class AppShell extends StatelessWidget {
  static const double tabletBreakpoint = 600.0;
  static const double desktopBreakpoint = 1024.0;

  static const List<AppNavDestination> destinations = [
    AppNavDestination(
      path: AppRoutes.home,
      label: 'Início',
      icon: Icons.school_outlined,
      selectedIcon: Icons.school,
      showInMobileBar: true,
    ),
    AppNavDestination(
      path: AppRoutes.curriculum,
      label: 'Matriz',
      icon: Icons.menu_book_outlined,
      selectedIcon: Icons.menu_book,
      showInMobileBar: true,
    ),
    AppNavDestination(
      path: AppRoutes.projects,
      label: 'Projetos',
      icon: Icons.workspaces_outline,
      selectedIcon: Icons.workspaces,
      showInMobileBar: true,
    ),
    AppNavDestination(
      path: AppRoutes.events,
      label: 'Eventos',
      icon: Icons.event_outlined,
      selectedIcon: Icons.event,
      showInMobileBar: true,
    ),
    AppNavDestination(
      path: AppRoutes.quiz,
      label: 'Quiz',
      icon: Icons.quiz_outlined,
      selectedIcon: Icons.quiz,
      showInMobileBar: true,
    ),
    AppNavDestination(
      path: AppRoutes.testimonials,
      label: 'Depoimentos',
      icon: Icons.format_quote_outlined,
      selectedIcon: Icons.format_quote,
    ),
    AppNavDestination(
      path: AppRoutes.contact,
      label: 'Dúvidas',
      icon: Icons.help_outline,
      selectedIcon: Icons.help,
    ),
    AppNavDestination(
      path: AppRoutes.publicMetrics,
      label: 'Métricas',
      icon: Icons.insights_outlined,
      selectedIcon: Icons.insights,
    ),
  ];

  final String title;
  final String currentLocation;
  final Widget child;
  final ValueChanged<String> onNavigate;
  final VoidCallback onOpenPrivacy;
  final VoidCallback onOpenAdmin;
  final VoidCallback? onOpenDesignSystemGallery;

  const AppShell({
    super.key,
    required this.title,
    required this.currentLocation,
    required this.child,
    required this.onNavigate,
    required this.onOpenPrivacy,
    required this.onOpenAdmin,
    this.onOpenDesignSystemGallery,
  });

  int _resolveIndex(List<AppNavDestination> items) {
    final exact = items.indexWhere((d) => d.path == currentLocation);
    if (exact != -1) return exact;
    for (var i = 0; i < items.length; i++) {
      final path = items[i].path;
      if (path != AppRoutes.home && currentLocation.startsWith('$path/')) {
        return i;
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isMobile = width < tabletBreakpoint;
    final isDesktop = width > desktopBreakpoint;
    final mobileDestinations =
        destinations.where((d) => d.showInMobileBar).toList(growable: false);

    final actions = <Widget>[
      if (kDebugMode && onOpenDesignSystemGallery != null)
        IconButton(
          key: const Key('appbar_ds_gallery_button'),
          icon: const Icon(Icons.palette_outlined),
          tooltip: 'Design System Gallery',
          onPressed: onOpenDesignSystemGallery,
        ),
      IconButton(
        key: const Key('appbar_settings_button'),
        icon: const Icon(Icons.settings),
        tooltip: 'Configurações de Privacidade',
        onPressed: onOpenPrivacy,
      ),
      IconButton(
        key: const Key('appbar_admin_button'),
        icon: const Icon(Icons.admin_panel_settings_outlined),
        tooltip: 'Área Administrativa',
        onPressed: onOpenAdmin,
      ),
    ];

    if (isMobile) {
      final selectedIndex = _resolveIndex(mobileDestinations);
      return Scaffold(
        appBar: DsAppBar(
          title: title,
          showConnectivityIndicator: true,
          actions: actions,
        ),
        body: child,
        bottomNavigationBar: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: (index) =>
              onNavigate(mobileDestinations[index].path),
          destinations: [
            for (final dest in mobileDestinations)
              NavigationDestination(
                icon: Icon(dest.icon),
                selectedIcon: Icon(dest.selectedIcon),
                label: dest.label,
              ),
          ],
        ),
      );
    }

    final selectedIndex = _resolveIndex(destinations);
    return Scaffold(
      appBar: DsAppBar(
        title: title,
        showConnectivityIndicator: true,
        actions: actions,
      ),
      body: Row(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: NavigationRail(
                      extended: isDesktop,
                      selectedIndex: selectedIndex,
                      labelType: isDesktop
                          ? NavigationRailLabelType.none
                          : NavigationRailLabelType.all,
                      onDestinationSelected: (index) =>
                          onNavigate(destinations[index].path),
                      destinations: [
                        for (final dest in destinations)
                          NavigationRailDestination(
                            icon: Icon(dest.icon),
                            selectedIcon: Icon(dest.selectedIcon),
                            label: Text(dest.label),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ],
      ),
    );
  }
}
