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
      ref.read(adminUsersNotifierProvider.notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final isCoordinator = authState.isCoordinator;
    final currentUser = authState.user;
    final usersState = ref.watch(adminUsersNotifierProvider);

    ref.listen<AdminUsersState>(adminUsersNotifierProvider, (previous, next) {
      if (next.errorMessage != null && next.errorMessage != previous?.errorMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.errorMessage!),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      } else if (next.feedbackMessage != null && next.feedbackMessage != previous?.feedbackMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(next.feedbackMessage!)),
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
            onPressed: () => ref.read(adminUsersNotifierProvider.notifier).load(),
          ),
      ],
      floatingActionButton: isCoordinator
          ? FloatingActionButton.extended(
              key: const Key('new_admin_user_button'),
              onPressed: () => _showUserDialog(context),
              icon: const Icon(Icons.person_add),
              label: const Text('Novo usuário'),
            )
          : null,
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
                        color: Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Acesso restrito à coordenação.',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Apenas usuários com papel de coordenador podem visualizar e gerenciar contas administrativas.',
                        style: Theme.of(context).textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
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
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                )
              else ...[
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: usersState.items.length,
                  separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final user = usersState.items[index];
                    final isSelf = currentUser != null && user.id == currentUser.id;
                    final roleTone = user.isCoordinator ? DsBadgeTone.info : DsBadgeTone.neutral;
                    final statusTone = user.isActive ? DsBadgeTone.success : DsBadgeTone.error;

                    return DsCard(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.name,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    user.email,
                                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (isSelf) ...[
                                      const DsBadge(
                                        label: 'Sua conta',
                                        tone: DsBadgeTone.info,
                                      ),
                                      const SizedBox(width: AppSpacing.xs),
                                    ],
                                    DsBadge(
                                      label: user.role.label,
                                      tone: roleTone,
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    DsBadge(
                                      label: user.isActive ? 'Ativo' : 'Inativo',
                                      tone: statusTone,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: () => _showUserDialog(context, userToEdit: user),
                                  icon: const Icon(Icons.edit_outlined, size: 18),
                                  label: const Text('Editar'),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Tooltip(
                                  message: isSelf
                                      ? 'Não é possível desativar a própria conta'
                                      : (user.isActive ? 'Desativar usuário' : 'Ativar usuário'),
                                  child: TextButton.icon(
                                    key: Key('toggle_user_active_${user.id}'),
                                    onPressed: isSelf
                                        ? null
                                        : () async {
                                            final updatedActive = !user.isActive;
                                            await ref
                                                .read(adminUsersNotifierProvider.notifier)
                                                .updateUser(
                                                  user.id,
                                                  AdminUserUpdateRequest(isActive: updatedActive),
                                                );
                                          },
                                    icon: Icon(
                                      user.isActive ? Icons.block : Icons.check_circle_outline,
                                      size: 18,
                                    ),
                                    label: Text(user.isActive ? 'Desativar' : 'Ativar'),
                                  ),
                                ),
                              ],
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
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton(
                          onPressed: usersState.offset > 0 && !usersState.isLoading
                              ? () => ref.read(adminUsersNotifierProvider.notifier).previousPage()
                              : null,
                          child: const Text('Anterior'),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        OutlinedButton(
                          onPressed: (usersState.offset + usersState.limit < usersState.total) &&
                                  !usersState.isLoading
                              ? () => ref.read(adminUsersNotifierProvider.notifier).nextPage()
                              : null,
                          child: const Text('Próxima'),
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
    final isEditing = userToEdit != null;
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController(text: userToEdit?.name ?? '');
    final emailController = TextEditingController(text: userToEdit?.email ?? '');
    final passwordController = TextEditingController();
    AdminRole selectedRole = userToEdit?.role ?? AdminRole.editor;
    bool isActive = userToEdit?.isActive ?? true;

    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(isEditing ? 'Editar Usuário' : 'Novo Usuário Administrativo'),
              content: SizedBox(
                width: 400,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DsTextField(
                          controller: nameController,
                          label: 'Nome Completo',
                          validator: (v) => v == null || v.trim().isEmpty ? 'Informe o nome' : null,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        DsTextField(
                          controller: emailController,
                          label: 'E-mail',
                          enabled: !isEditing,
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'Informe o e-mail';
                            if (!v.contains('@')) return 'E-mail inválido';
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.md),
                        DsTextField(
                          controller: passwordController,
                          label: isEditing ? 'Nova Senha (opcional)' : 'Senha (mín. 8 caracteres)',
                          obscureText: true,
                          validator: (v) {
                            if (!isEditing && (v == null || v.length < 8)) {
                              return 'A senha deve ter pelo menos 8 caracteres';
                            }
                            if (isEditing && v != null && v.isNotEmpty && v.length < 8) {
                              return 'A senha deve ter pelo menos 8 caracteres';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.md),
                        DropdownButtonFormField<AdminRole>(
                          initialValue: selectedRole,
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
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() => selectedRole = val);
                            }
                          },
                        ),
                        if (isEditing) ...[
                          const SizedBox(height: AppSpacing.md),
                          SwitchListTile(
                            title: const Text('Usuário Ativo'),
                            value: isActive,
                            onChanged: (val) {
                              setDialogState(() => isActive = val);
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancelar'),
                ),
                Consumer(
                  builder: (context, ref, _) {
                    final isSubmitting = ref.watch(adminUsersNotifierProvider).isSubmitting;
                    return DsButton(
                      label: isSubmitting ? 'Salvando...' : 'Salvar',
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              if (formKey.currentState?.validate() ?? false) {
                                final notifier = ref.read(adminUsersNotifierProvider.notifier);
                                bool success = false;
                                if (isEditing) {
                                  success = await notifier.updateUser(
                                    userToEdit.id,
                                    AdminUserUpdateRequest(
                                      name: nameController.text,
                                      role: selectedRole,
                                      isActive: isActive,
                                      password: passwordController.text.isNotEmpty
                                          ? passwordController.text
                                          : null,
                                    ),
                                  );
                                } else {
                                  success = await notifier.createUser(
                                    AdminUserCreateRequest(
                                      name: nameController.text,
                                      email: emailController.text,
                                      password: passwordController.text,
                                      role: selectedRole,
                                    ),
                                  );
                                }
                                if (success && dialogContext.mounted) {
                                  Navigator.of(dialogContext).pop();
                                }
                              }
                            },
                    );
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }
}
