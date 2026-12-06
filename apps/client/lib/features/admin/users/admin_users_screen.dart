import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/design_system.dart';
import '../../../core/navigation/app_routes.dart';
import '../auth/admin_user.dart';
import '../auth/auth_notifier.dart';
import '../content/admin_content_models.dart';
import '../shared/admin_scaffold.dart';
import 'admin_users_notifier.dart';

class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted && ref.read(authNotifierProvider).isCoordinator) {
        ref.read(adminUsersNotifierProvider.notifier).load();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final authState = ref.watch(authNotifierProvider);
    final isCoordinator = authState.isCoordinator;
    final currentUser = authState.user;
    final usersState = ref.watch(adminUsersNotifierProvider);

    ref.listen<AdminUsersState>(adminUsersNotifierProvider, (previous, next) {
      if (next.errorMessage != null &&
          next.errorMessage != previous?.errorMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              next.errorMessage!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onError,
              ),
            ),
            backgroundColor: colorScheme.error,
          ),
        );
      } else if (next.feedbackMessage != null &&
          next.feedbackMessage != previous?.feedbackMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.feedbackMessage!),
          ),
        );
      }
    });

    return AdminScaffold(
      currentRoute: AppRoutes.adminUsers,
      title: 'Usuários Administrativos',
      subtitle: 'Gerenciamento de contas, papéis e acessos',
      actions: [
        if (isCoordinator)
          IconButton(
            tooltip: 'Atualizar',
            icon: const Icon(Icons.refresh),
            onPressed: () =>
                ref.read(adminUsersNotifierProvider.notifier).load(),
          ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isCoordinator) ...[
              DsCard(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 48,
                        color: colorScheme.error,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Acesso restrito à coordenação.',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Apenas usuários com papel de coordenador podem visualizar e gerenciar contas administrativas.',
                        style: theme.textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.sm,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Contas administrativas',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  DsButton(
                    key: const Key('new_admin_user_button'),
                    label: 'Novo usuário',
                    icon: Icons.person_add,
                    onPressed: () => _showUserDialog(context),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (usersState.isLoading && usersState.items.isEmpty)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(AppSpacing.xxl),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (usersState.items.isEmpty)
                DsCard(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xxl),
                    child: Text(
                      'Nenhum usuário cadastrado.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                )
              else ...[
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: usersState.items.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final user = usersState.items[index];
                    final isSelf =
                        currentUser != null && user.id == currentUser.id;
                    final roleTone = user.isCoordinator
                        ? DsBadgeTone.info
                        : DsBadgeTone.neutral;
                    final statusTone =
                        user.isActive ? DsBadgeTone.success : DsBadgeTone.error;

                    return DsCard(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.xs,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  user.email,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                if (isSelf)
                                  const DsBadge(
                                    label: 'Sua conta',
                                    tone: DsBadgeTone.info,
                                  ),
                                DsBadge(
                                  label: user.role.label,
                                  tone: roleTone,
                                ),
                                DsBadge(
                                  label: user.isActive ? 'Ativo' : 'Inativo',
                                  tone: statusTone,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.end,
                                spacing: AppSpacing.sm,
                                runSpacing: AppSpacing.xs,
                                children: [
                                  DsButton(
                                    key: Key('edit_user_${user.id}'),
                                    label: 'Editar',
                                    icon: Icons.edit_outlined,
                                    variant: DsButtonVariant.text,
                                    size: DsButtonSize.small,
                                    onPressed: () =>
                                        _showUserDialog(context, userToEdit: user),
                                  ),
                                  Tooltip(
                                    message: isSelf
                                        ? 'Não é possível desativar a própria conta'
                                        : (user.isActive
                                            ? 'Desativar usuário'
                                            : 'Ativar usuário'),
                                    child: DsButton(
                                      key: Key('toggle_user_active_${user.id}'),
                                      label:
                                          user.isActive ? 'Desativar' : 'Ativar',
                                      icon: user.isActive
                                          ? Icons.block
                                          : Icons.check_circle_outline,
                                      variant: DsButtonVariant.text,
                                      size: DsButtonSize.small,
                                      isDestructive: user.isActive && !isSelf,
                                      onPressed: isSelf
                                          ? null
                                          : () async {
                                              await ref
                                                  .read(
                                                    adminUsersNotifierProvider
                                                        .notifier,
                                                  )
                                                  .updateUser(
                                                    user.id,
                                                    AdminUserUpdateRequest(
                                                      isActive: !user.isActive,
                                                    ),
                                                  );
                                            },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.lg),
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Total: ${usersState.total} usuários',
                      style: theme.textTheme.bodyMedium,
                    ),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        DsButton(
                          label: 'Anterior',
                          variant: DsButtonVariant.outlined,
                          size: DsButtonSize.small,
                          onPressed:
                              usersState.offset > 0 && !usersState.isLoading
                                  ? () => ref
                                      .read(adminUsersNotifierProvider.notifier)
                                      .previousPage()
                                  : null,
                        ),
                        DsButton(
                          label: 'Próxima',
                          variant: DsButtonVariant.outlined,
                          size: DsButtonSize.small,
                          onPressed: (usersState.offset + usersState.limit <
                                      usersState.total) &&
                                  !usersState.isLoading
                              ? () => ref
                                  .read(adminUsersNotifierProvider.notifier)
                                  .nextPage()
                              : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  void _showUserDialog(BuildContext context, {AdminManagedUser? userToEdit}) {
    showDialog<void>(
      context: context,
      builder: (_) => _AdminUserFormDialog(userToEdit: userToEdit),
    );
  }
}

class _AdminUserFormDialog extends ConsumerStatefulWidget {
  final AdminManagedUser? userToEdit;

  const _AdminUserFormDialog({this.userToEdit});

  @override
  ConsumerState<_AdminUserFormDialog> createState() =>
      _AdminUserFormDialogState();
}

class _AdminUserFormDialogState extends ConsumerState<_AdminUserFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late AdminRole _selectedRole;
  late bool _isActive;

  bool get _isEditing => widget.userToEdit != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.userToEdit?.name ?? '');
    _emailController =
        TextEditingController(text: widget.userToEdit?.email ?? '');
    _passwordController = TextEditingController();
    _selectedRole = widget.userToEdit?.role ?? AdminRole.editor;
    _isActive = widget.userToEdit?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final notifier = ref.read(adminUsersNotifierProvider.notifier);
    final trimmedName = _nameController.text.trim();
    final trimmedEmail = _emailController.text.trim();
    final password = _passwordController.text;

    final bool success;
    if (_isEditing) {
      success = await notifier.updateUser(
        widget.userToEdit!.id,
        AdminUserUpdateRequest(
          name: trimmedName,
          role: _selectedRole,
          isActive: _isActive,
          password: password.isNotEmpty ? password : null,
        ),
      );
    } else {
      success = await notifier.createUser(
        AdminUserCreateRequest(
          name: trimmedName,
          email: trimmedEmail,
          password: password,
          role: _selectedRole,
        ),
      );
    }

    if (success && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentUser = ref.watch(authNotifierProvider).user;
    final isSubmitting = ref.watch(adminUsersNotifierProvider).isSubmitting;
    final isSelf = _isEditing &&
        currentUser != null &&
        widget.userToEdit!.id == currentUser.id;

    return AlertDialog(
      title: Text(
        _isEditing ? 'Editar Usuário' : 'Novo Usuário Administrativo',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DsTextField(
                  controller: _nameController,
                  label: 'Nome Completo',
                  validator: (v) {
                    final trimmed = v?.trim() ?? '';
                    if (trimmed.isEmpty) return 'Informe o nome';
                    if (trimmed.length < 2 || trimmed.length > 120) {
                      return 'O nome deve ter entre 2 e 120 caracteres';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                DsTextField(
                  controller: _emailController,
                  label: 'E-mail',
                  enabled: !_isEditing,
                  validator: (v) {
                    final trimmed = v?.trim() ?? '';
                    if (trimmed.isEmpty) return 'Informe o e-mail';
                    if (!trimmed.contains('@')) return 'E-mail inválido';
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                DsTextField(
                  controller: _passwordController,
                  label: _isEditing
                      ? 'Nova Senha (opcional)'
                      : 'Senha (mín. 8 caracteres)',
                  obscureText: true,
                  validator: (v) {
                    final value = v ?? '';
                    if (!_isEditing) {
                      if (value.trim().isEmpty || value.length < 8) {
                        return 'A senha deve ter pelo menos 8 caracteres válidos';
                      }
                    } else if (value.isNotEmpty) {
                      if (value.trim().isEmpty || value.length < 8) {
                        return 'A senha deve ter pelo menos 8 caracteres válidos';
                      }
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<AdminRole>(
                  initialValue: _selectedRole,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Papel Administrativo',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: AdminRole.editor,
                      child: Text('Editor'),
                    ),
                    DropdownMenuItem(
                      value: AdminRole.coordenador,
                      child: Text('Coordenador'),
                    ),
                  ],
                  onChanged: isSelf
                      ? null
                      : (val) {
                          if (val != null) {
                            setState(() => _selectedRole = val);
                          }
                        },
                ),
                if (_isEditing) ...[
                  const SizedBox(height: AppSpacing.md),
                  SwitchListTile(
                    title: const Text('Usuário ativo'),
                    value: _isActive,
                    onChanged: isSelf
                        ? null
                        : (val) {
                            setState(() => _isActive = val);
                          },
                  ),
                ],
                if (isSelf) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Não é possível alterar o próprio papel ou desativar a própria conta.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        DsButton(
          label: 'Cancelar',
          variant: DsButtonVariant.text,
          onPressed: isSubmitting ? null : () => Navigator.of(context).pop(),
        ),
        DsButton(
          label: isSubmitting ? 'Salvando...' : 'Salvar',
          isLoading: isSubmitting,
          onPressed: isSubmitting ? null : _submit,
        ),
      ],
    );
  }
}
