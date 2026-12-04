import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/core/app_info.dart';
import 'package:kuanto_app/core/sync/sync_provider.dart';
import 'package:kuanto_app/core/theme/app_theme.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/auth/provider/biometric_provider.dart';
import 'package:kuanto_app/features/auth/repository/auth_repository.dart';
import 'package:kuanto_app/features/capture_notifications/provider/captured_transactions_provider.dart';
import 'package:kuanto_app/features/navigation/provider/navigation_provider.dart';
import 'package:kuanto_app/features/settings/ui/widgets/theme_color_picker.dart';
import 'package:kuanto_app/features/sharing/provider/sharing_provider.dart';

/// Drawer de configurações que abre a partir do menu hambúrguer no Dashboard.
class SettingsDrawer extends ConsumerWidget {
  const SettingsDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final themeMode = ref.watch(themeModeProvider);
    final bioState = ref.watch(biometricLockProvider);

    return Drawer(
      width: MediaQuery.of(context).size.width * 0.85,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Cabeçalho do drawer
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Configurações',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Seção do usuário
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.primary,
                  child: Text(
                    user?.username.substring(0, 1).toUpperCase() ?? 'U',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
                title: Text(user?.username ?? 'Usuário'),
                subtitle: Text(user?.email ?? ''),
              ),
            ),
            const SizedBox(height: 16),

            // Seção Aparência
            const Text('Aparência',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.brightness_6),
                    title: const Text('Tema'),
                    subtitle: Text(
                      themeMode == ThemeMode.light
                          ? 'Claro'
                          : themeMode == ThemeMode.dark
                              ? 'Escuro'
                              : 'Sistema',
                    ),
                    trailing: PopupMenuButton<ThemeMode>(
                      initialValue: themeMode,
                      onSelected: (mode) => ref
                          .read(themeModeProvider.notifier)
                          .setThemeMode(mode),
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                            value: ThemeMode.system, child: Text('Sistema')),
                        const PopupMenuItem(
                            value: ThemeMode.light, child: Text('Claro')),
                        const PopupMenuItem(
                            value: ThemeMode.dark, child: Text('Escuro')),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.color_lens),
                    title: const Text('Cor principal'),
                    subtitle: const Text('Toque para escolher'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 10,
                          backgroundColor: ref.watch(themeColorProvider),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => const ThemeColorPickerDialog(),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.widgets_outlined),
                    title: const Text('Widgets da tela inicial'),
                    subtitle: const Text(
                      'Lançamento rápido, gráficos e resumo',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(RouteNames.widgetsSettings),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Seção Organização
            const Text('Organização',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.credit_card_outlined),
                    title: const Text('Cartões de crédito'),
                    subtitle: const Text('Gerenciar faturas, limites e datas'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.of(context).pop();
                      ref.read(bottomNavIndexProvider.notifier).state =
                          AppTab.cards;
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.category_outlined),
                    title: const Text('Categorias de gastos'),
                    subtitle: const Text('Alimentação, Transporte, Moradia…'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(RouteNames.categories),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.sell_outlined),
                    title: const Text('Tags / Viagens'),
                    subtitle:
                        const Text('Centros de custo, viagens e projetos'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push(RouteNames.tags);
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.receipt_long_outlined),
                    title: const Text('Todas as transações'),
                    subtitle: const Text('Histórico completo de lançamentos'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(RouteNames.transactions),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.repeat),
                    title: const Text('Transações recorrentes'),
                    subtitle: const Text('Contas fixas e assinaturas'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(RouteNames.recurring),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.upload_file),
                    title:
                        const Text('Importar extrato / fatura (OFX, CSV, PDF)'),
                    subtitle:
                        const Text('Importe faturas e extratos bancários'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push(RouteNames.imports);
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: const Text('Metas'),
                    subtitle:
                        const Text('Objetivos e quanto falta para alcançar'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(RouteNames.goals),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.savings_outlined),
                    title: const Text('Cofres do Casal'),
                    subtitle: const Text(
                      'Guardar juntos, % de cada um e prazo até a meta',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(RouteNames.vaults),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.auto_awesome),
                    title: const Text('Fechamento do mês'),
                    subtitle: const Text('Revise o resumo do mês que passou'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(RouteNames.monthlyWrapped),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Seção Captura inteligente
            const Text('Captura inteligente',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: const Text('Comprovantes compartilhados'),
                subtitle: const Text('Revisar e confirmar rascunhos'),
                trailing: _PendingCapturesBadge(),
                onTap: () => context.push(RouteNames.captureReview),
              ),
            ),
            const SizedBox(height: 16),

            // Seção Dados
            const Text('Dados',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.notifications_outlined),
                    title: const Text('Notificações'),
                    subtitle: const Text('Escolher quantos dias antes avisar'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(RouteNames.notificationSettings),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.backup_outlined),
                    title: const Text('Backup e restauração'),
                    subtitle:
                        const Text('Exportar JSON ou restaurar seus dados'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(RouteNames.backup),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.cloud_sync),
                    title: const Text('Sincronizar agora'),
                    subtitle: const Text(
                        'Enviar dados locais e restaurar do servidor'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        final result = await runFullRestore(ref);
                        messenger.showSnackBar(
                          SnackBar(content: Text(result.summary)),
                        );
                      } catch (e) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(e.toString()),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.sync),
                    title: const Text('Sincronizar com o parceiro'),
                    subtitle:
                        const Text('Enviar dados locais e receber do parceiro'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        final result = await runSharingSync(ref);
                        messenger.showSnackBar(
                          SnackBar(content: Text(result.summary)),
                        );
                      } catch (e) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(e.toString()),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.people),
                    title: const Text('Compartilhamento'),
                    subtitle: const Text(
                        'Conectar com parceiro e escolher o que compartilhar'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(RouteNames.sharing),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Seção Segurança
            const Text('Segurança',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Card(
              child: SwitchListTile(
                secondary: const Icon(Icons.fingerprint),
                title: const Text('Bloqueio por biometria'),
                subtitle: Text(
                  !bioState.isLoading && !bioState.isAvailable
                      ? 'Indisponível neste dispositivo'
                      : bioState.isEnabled
                          ? 'Exige biometria ou senha ao abrir o app'
                          : 'Proteger o acesso com biometria ou senha',
                ),
                value: bioState.isEnabled,
                onChanged: bioState.isLoading || bioState.isAuthenticating
                    ? null
                    : (newValue) async {
                        final ok = await ref
                            .read(biometricLockProvider.notifier)
                            .setEnabled(newValue);
                        if (!context.mounted) return;
                        if (ok) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                newValue
                                    ? 'Bloqueio por biometria ativado'
                                    : 'Bloqueio por biometria desativado',
                              ),
                            ),
                          );
                        } else {
                          final err = ref
                              .read(biometricLockProvider)
                              .errorMessage;
                          if (err != null && err.isNotEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(err),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        }
                      },
              ),
            ),
            const SizedBox(height: 16),

            // Seção Conta
            const Text('Conta',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.lock),
                    title: const Text('Alterar senha'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {},
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading:
                        const Icon(Icons.delete_forever, color: Colors.red),
                    title: const Text('Excluir conta',
                        style: TextStyle(color: Colors.red)),
                    onTap: () => _confirmDeleteAccount(context, ref),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.logout, color: AppColors.primary),
                    title: const Text('Sair',
                        style: TextStyle(color: AppColors.primary)),
                    onTap: () async {
                      await ref.read(authControllerProvider.notifier).logout();
                      ref.read(bottomNavIndexProvider.notifier).state =
                          AppTab.home;
                      if (context.mounted) context.go('/login');
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Seção Sobre
            const Text('Sobre',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('Versão do app'),
                subtitle: Text(
                  ref.watch(appVersionProvider).valueOrNull ?? 'Carregando...',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAccount(
      BuildContext context, WidgetRef ref) async {
    final isGuest = await ref.read(authRepositoryProvider).isGuestMode();
    if (!context.mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir conta permanentemente?'),
        content: Text(
          'Todos os seus dados locais (transações, cupons, cartões, metas e '
          'planejamento)${isGuest ? '' : ' e da sua conta no servidor'} serão '
          'apagados de forma irreversível.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Excluir conta'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref.read(authControllerProvider.notifier).deleteAccount();
    if (!context.mounted) return;

    if (ok) {
      ref.read(bottomNavIndexProvider.notifier).state = AppTab.home;
      context.go('/login');
    } else {
      final error = ref.read(authControllerProvider).error ??
          'Não foi possível excluir a conta.';
      messenger.showSnackBar(
        SnackBar(content: Text(error), backgroundColor: Colors.red),
      );
    }
  }
}

class _PendingCapturesBadge extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countAsync = ref.watch(pendingCapturesCountProvider);
    final count = countAsync.valueOrNull ?? 0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (count > 0)
          Badge(
            label: Text('$count'),
            child: const Icon(Icons.chevron_right),
          )
        else
          const Icon(Icons.chevron_right),
      ],
    );
  }
}
