import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import 'auth_notifier.dart';
import 'auth_state.dart';

class AdminLoginScreen extends ConsumerStatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  ConsumerState<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends ConsumerState<AdminLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) {
      return;
    }

    final ok = await ref.read(authNotifierProvider.notifier).login(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );

    if (ok && mounted) {
      final router = GoRouter.maybeOf(context);
      router?.go(AppRoutes.adminDashboard);
    }
  }

  String? _validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty || !trimmed.contains('@') || !trimmed.contains('.')) {
      return 'Informe um e-mail válido.';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Informe sua senha.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final customColors = context.customColors;
    final isSubmitting = authState.status == AuthStatus.authenticating ||
        authState.status == AuthStatus.restoring;

    return Scaffold(
      appBar: DsAppBar(
        title: 'Acesso Administrativo',
        subtitle: 'DSM Conecta • Coordenação e Editores',
        actions: [
          IconButton(
            tooltip: 'Voltar ao aplicativo público',
            icon: const Icon(Icons.home_outlined),
            onPressed: () {
              final router = GoRouter.maybeOf(context);
              router?.go(AppRoutes.home);
            },
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: AppSpacing.pagePadding,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: DsCard.institutional(
              title: 'Entrar no Painel Administrativo',
              subtitle:
                  'Acesso restrito a editores e coordenação do curso DSM.',
              leading: Icon(
                Icons.admin_panel_settings_outlined,
                color: colorScheme.primary,
              ),
              body: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (authState.errorMessage != null) ...[
                      _AuthAlertBanner(
                        message: authState.errorMessage!,
                        isWarning: authState.sessionExpired,
                        backgroundColor: authState.sessionExpired
                            ? customColors.warningContainer
                            : colorScheme.errorContainer,
                        foregroundColor: authState.sessionExpired
                            ? customColors.onWarningContainer
                            : colorScheme.onErrorContainer,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    DsTextField(
                      key: const Key('admin_login_email_field'),
                      controller: _emailController,
                      label: 'E-mail institucional',
                      hintText: 'coordenacao@fatec.sp.gov.br',
                      prefixIcon: const Icon(Icons.email_outlined),
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      enabled: !isSubmitting,
                      validator: _validateEmail,
                      onChanged: (_) =>
                          ref.read(authNotifierProvider.notifier).clearError(),
                      onFieldSubmitted: (_) =>
                          _passwordFocusNode.requestFocus(),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DsTextField(
                      key: const Key('admin_login_password_field'),
                      controller: _passwordController,
                      focusNode: _passwordFocusNode,
                      label: 'Senha',
                      prefixIcon: const Icon(Icons.lock_outline),
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      enabled: !isSubmitting,
                      validator: _validatePassword,
                      onChanged: (_) =>
                          ref.read(authNotifierProvider.notifier).clearError(),
                      onFieldSubmitted: (_) => _submit(),
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? 'Mostrar senha'
                            : 'Ocultar senha',
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscurePassword = !_obscurePassword;
                          });
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    DsButton(
                      key: const Key('admin_login_submit_button'),
                      label: 'Entrar',
                      icon: Icons.login,
                      isExpanded: true,
                      isLoading: isSubmitting,
                      onPressed: isSubmitting ? null : _submit,
                    ),
                  ],
                ),
              ),
              footer: Row(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Sessão protegida por JWT e canal cifrado em produção (RNF12).',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthAlertBanner extends StatelessWidget {
  final String message;
  final bool isWarning;
  final Color backgroundColor;
  final Color foregroundColor;

  const _AuthAlertBanner({
    required this.message,
    required this.isWarning,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('admin_login_error_banner'),
        padding: const EdgeInsets.all(AppSpacing.sm + 4),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: AppRadius.borderMd,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isWarning ? Icons.schedule_outlined : Icons.error_outline,
              color: foregroundColor,
              size: 20,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: foregroundColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
