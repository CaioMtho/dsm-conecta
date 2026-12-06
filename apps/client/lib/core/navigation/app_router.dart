import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/design_system_gallery/design_system_gallery_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../design_system/design_system.dart';
import 'app_routes.dart';
import 'app_shell.dart';
import 'telemetry_route_observer.dart';

GoRouter createAppRouter({
  required NavigatorObserver observer,
  GlobalKey<NavigatorState>? navigatorKey,
  String initialLocation = AppRoutes.home,
}) {
  Widget wrapInShell(
    BuildContext context,
    GoRouterState state, {
    required String title,
    required Widget child,
  }) {
    return AppShell(
      title: title,
      currentLocation: state.uri.path,
      onNavigate: (path) => context.go(path),
      onOpenPrivacy: () => context.push(AppRoutes.privacy),
      onOpenAdmin: () => context.go(AppRoutes.adminLogin),
      onOpenDesignSystemGallery: kDebugMode
          ? () => context.push(AppRoutes.designSystemGallery)
          : null,
      child: child,
    );
  }

  return GoRouter(
    navigatorKey: navigatorKey,
    initialLocation: initialLocation,
    observers: [observer],
    routes: [
      GoRoute(
        path: AppRoutes.home,
        name: 'HomeScreen',
        builder: (context, state) => wrapInShell(
          context,
          state,
          title: 'DSM Conecta',
          child: const _RouteSectionPlaceholder(
            title: 'DSM Conecta - Cliente Flutter',
            subtitle:
                'Curso de Desenvolvimento de Software Multiplataforma • FATEC Zona Sul',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.curriculum,
        name: 'CurriculumScreen',
        builder: (context, state) => wrapInShell(
          context,
          state,
          title: 'Matriz Curricular',
          child: const _RouteSectionPlaceholder(
            title: 'Matriz Curricular',
            subtitle: 'Disciplinas do curso DSM (6 semestres).',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.projects,
        name: 'ProjectsScreen',
        builder: (context, state) => wrapInShell(
          context,
          state,
          title: 'Projetos',
          child: const _RouteSectionPlaceholder(
            title: 'Vitrine de Projetos',
            subtitle: 'Projetos acadêmicos desenvolvidos pelos estudantes.',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.projectDetail,
        name: 'ProjectDetailScreen',
        builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          return wrapInShell(
            context,
            state,
            title: 'Detalhes do Projeto',
            child: _RouteSectionPlaceholder(
              title: 'Projeto #$id',
              subtitle: 'Detalhes do projeto acadêmico.',
            ),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.testimonials,
        name: 'TestimonialsScreen',
        builder: (context, state) => wrapInShell(
          context,
          state,
          title: 'Depoimentos',
          child: const _RouteSectionPlaceholder(
            title: 'Depoimentos',
            subtitle: 'Relatos de estudantes e egressos do curso DSM.',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.events,
        name: 'EventsScreen',
        builder: (context, state) => wrapInShell(
          context,
          state,
          title: 'Eventos',
          child: const _RouteSectionPlaceholder(
            title: 'Agenda de Eventos',
            subtitle: 'Feiras, palestras e vestibular da FATEC Zona Sul.',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.eventDetail,
        name: 'EventDetailScreen',
        builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          return wrapInShell(
            context,
            state,
            title: 'Detalhes do Evento',
            child: _RouteSectionPlaceholder(
              title: 'Evento #$id',
              subtitle: 'Informações e check-in do evento.',
            ),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.contact,
        name: 'ContactScreen',
        builder: (context, state) => wrapInShell(
          context,
          state,
          title: 'Dúvidas e FAQ',
          child: const _RouteSectionPlaceholder(
            title: 'Dúvidas e Contato',
            subtitle: 'Perguntas frequentes e canal direto com a coordenação.',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.quiz,
        name: 'QuizScreen',
        builder: (context, state) => wrapInShell(
          context,
          state,
          title: 'Quiz Vocacional',
          child: const _RouteSectionPlaceholder(
            title: 'Quiz Vocacional DSM',
            subtitle: 'Descubra seu perfil em desenvolvimento multiplataforma.',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.publicMetrics,
        name: 'PublicMetricsScreen',
        builder: (context, state) => wrapInShell(
          context,
          state,
          title: 'Métricas Públicas',
          child: const _RouteSectionPlaceholder(
            title: 'Painel Público de Métricas',
            subtitle: 'Indicadores agregados e transparência de dados abertos.',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.privacy,
        name: 'SettingsScreen',
        builder: (context, state) => const SettingsScreen(),
      ),
      if (kDebugMode)
        GoRoute(
          path: AppRoutes.designSystemGallery,
          name: 'DesignSystemGalleryScreen',
          builder: (context, state) => const DesignSystemGalleryScreen(),
        ),
      GoRoute(
        path: AppRoutes.adminLogin,
        name: 'AdminLoginScreen',
        builder: (context, state) => const _AdminRouteScaffold(
          title: 'Acesso Administrativo',
          subtitle: 'Autenticação da coordenação e editores do DSM Conecta.',
        ),
      ),
      GoRoute(
        path: AppRoutes.adminDashboard,
        name: 'AdminDashboardScreen',
        builder: (context, state) => const _AdminRouteScaffold(
          title: 'Dashboard Analítico',
          subtitle: 'Métricas em tempo real, histórico e exportação.',
        ),
      ),
      GoRoute(
        path: AppRoutes.adminContent,
        name: 'AdminContentScreen',
        builder: (context, state) => const _AdminRouteScaffold(
          title: 'Gestão de Conteúdo',
          subtitle: 'CRUD institucional e aprovação editorial.',
        ),
      ),
      GoRoute(
        path: AppRoutes.adminMessages,
        name: 'AdminMessagesScreen',
        builder: (context, state) => const _AdminRouteScaffold(
          title: 'Dúvidas Recebidas',
          subtitle: 'Atendimento às mensagens dos visitantes.',
        ),
      ),
      GoRoute(
        path: AppRoutes.adminUsers,
        name: 'AdminUsersScreen',
        builder: (context, state) => const _AdminRouteScaffold(
          title: 'Usuários Administrativos',
          subtitle: 'Gestão de acessos e papéis (RBAC).',
        ),
      ),
    ],
  );
}

final rootNavigatorKeyProvider = Provider<GlobalKey<NavigatorState>>(
  (ref) => GlobalKey<NavigatorState>(),
);

final appRouterProvider = Provider<GoRouter>((ref) {
  final observer = ref.watch(telemetryRouteObserverProvider);
  final navigatorKey = ref.watch(rootNavigatorKeyProvider);
  final router = createAppRouter(
    observer: observer,
    navigatorKey: navigatorKey,
  );
  ref.onDispose(router.dispose);
  return router;
});

class _RouteSectionPlaceholder extends StatelessWidget {
  final String title;
  final String subtitle;

  const _RouteSectionPlaceholder({
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: AppSpacing.pagePadding,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: DsCard.institutional(
            title: title,
            subtitle: 'DSM Conecta',
            leading: const Icon(Icons.school),
            body: Text(subtitle, style: theme.textTheme.bodyMedium),
          ),
        ),
      ),
    );
  }
}

class _AdminRouteScaffold extends StatelessWidget {
  final String title;
  final String subtitle;

  const _AdminRouteScaffold({
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: DsAppBar(
        title: title,
        showConnectivityIndicator: true,
        actions: [
          IconButton(
            tooltip: 'Voltar ao aplicativo público',
            icon: const Icon(Icons.home_outlined),
            onPressed: () => context.go(AppRoutes.home),
          ),
        ],
      ),
      body: _RouteSectionPlaceholder(title: title, subtitle: subtitle),
    );
  }
}
