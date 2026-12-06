import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import '../auth/auth_notifier.dart';

class AdminScaffold extends ConsumerWidget {
  final String currentRoute;
  final String title;
  final String? subtitle;
  final Widget body;
  final List<Widget> actions;
  final Widget? floatingActionButton;

  const AdminScaffold({
    super.key,
    required this.currentRoute,
    required this.title,
    this.subtitle,
    required this.body,
    this.actions = const [],
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authNotifierProvider);
    final isCoordinator = authState.isCoordinator;
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < 600;
    final isWide = width >= 1024;

    final destinations = <_AdminNavDestination>[
      const _AdminNavDestination(
        label: 'Dashboard',
        route: AppRoutes.adminDashboard,
        icon: Icon(Icons.analytics_outlined),
        selectedIcon: Icon(Icons.analytics),
      ),
      const _AdminNavDestination(
        label: 'Conteúdo',
        route: AppRoutes.adminContent,
        icon: Icon(Icons.edit_note_outlined),
        selectedIcon: Icon(Icons.edit_note),
      ),
      const _AdminNavDestination(
        label: 'Dúvidas',
        route: AppRoutes.adminMessages,
        icon: Icon(Icons.question_answer_outlined),
        selectedIcon: Icon(Icons.question_answer),
      ),
      if (isCoordinator)
        const _AdminNavDestination(
          label: 'Usuários',
          route: AppRoutes.adminUsers,
          icon: Icon(Icons.manage_accounts_outlined),
          selectedIcon: Icon(Icons.manage_accounts),
        ),
    ];

    int selectedIndex = destinations.indexWhere((d) => d.route == currentRoute);
    if (selectedIndex < 0) selectedIndex = 0;

    final allActions = <Widget>[
      ...actions,
      IconButton(
        tooltip: 'Voltar ao aplicativo público',
        icon: const Icon(Icons.home_outlined),
        onPressed: () => GoRouter.maybeOf(context)?.go(AppRoutes.home),
      ),
      IconButton(
        key: const Key('admin_logout_button'),
        tooltip: 'Sair',
        icon: const Icon(Icons.logout),
        onPressed: () async {
          await ref.read(authNotifierProvider.notifier).logout();
          if (context.mounted) {
            GoRouter.maybeOf(context)?.go(AppRoutes.adminLogin);
          }
        },
      ),
    ];

    final appBar = DsAppBar(
      title: title,
      subtitle: subtitle,
      actions: allActions,
    );

    if (isCompact) {
      return Scaffold(
        appBar: appBar,
        body: body,
        floatingActionButton: floatingActionButton,
        bottomNavigationBar: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: (index) {
            final dest = destinations[index];
            if (dest.route != currentRoute) {
              GoRouter.maybeOf(context)?.go(dest.route);
            }
          },
          destinations: [
            for (final d in destinations)
              NavigationDestination(
                icon: d.icon,
                selectedIcon: d.selectedIcon,
                label: d.label,
              ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: Row(
        children: [
          NavigationRail(
            extended: isWide,
            selectedIndex: selectedIndex,
            onDestinationSelected: (index) {
              final dest = destinations[index];
              if (dest.route != currentRoute) {
                GoRouter.maybeOf(context)?.go(dest.route);
              }
            },
            destinations: [
              for (final d in destinations)
                NavigationRailDestination(
                  icon: d.icon,
                  selectedIcon: d.selectedIcon,
                  label: Text(d.label),
                ),
            ],
          ),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(child: body),
        ],
      ),
      floatingActionButton: floatingActionButton,
    );
  }
}

class _AdminNavDestination {
  final String label;
  final String route;
  final Widget icon;
  final Widget selectedIcon;

  const _AdminNavDestination({
    required this.label,
    required this.route,
    required this.icon,
    required this.selectedIcon,
  });
}
