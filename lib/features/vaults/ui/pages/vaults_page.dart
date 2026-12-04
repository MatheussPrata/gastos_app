import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/core/theme/app_theme.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/sharing/provider/sharing_provider.dart';
import 'package:kuanto_app/features/vaults/models/vault_models.dart';
import 'package:kuanto_app/features/vaults/provider/vaults_provider.dart';
import 'package:kuanto_app/features/vaults/repository/vaults_repository.dart';
import 'package:kuanto_app/features/vaults/ui/widgets/vault_form_dialog.dart';

class VaultsPage extends ConsumerStatefulWidget {
  const VaultsPage({super.key});

  @override
  ConsumerState<VaultsPage> createState() => _VaultsPageState();
}

class _VaultsPageState extends ConsumerState<VaultsPage> {
  final _currency = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  bool _busy = false;

  bool get _isGuest {
    final email = ref.watch(currentUserProvider)?.email ?? '';
    return email.endsWith('@local');
  }

  Future<void> _createVault() async {
    final connection = ref.read(sharingConnectionProvider).valueOrNull;
    final result = await showVaultFormDialog(
      context,
      hasPartner: connection != null,
    );
    if (result == null) return;

    setState(() => _busy = true);
    try {
      await ref.read(vaultsRepositoryProvider).createVault(
            name: result.name,
            description: result.description,
            periodType: result.periodType,
            targetAmount: result.targetAmount,
            monthlyTarget: result.monthlyTarget,
            color: result.color,
            icon: result.icon,
            isShared: result.isShared,
          );
      ref.invalidate(vaultsListProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Cofre "${result.name}" criado!'),
            backgroundColor: AppColors.income,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _quickDeposit(Vault vault) async {
    final result = await showVaultEntryDialog(context, initialType: 'deposit');
    if (result == null) return;

    setState(() => _busy = true);
    try {
      await ref.read(vaultsRepositoryProvider).addEntry(
            vaultId: vault.id,
            amount: result.amount,
            entryType: result.entryType,
            note: result.note,
          );
      ref
        ..invalidate(vaultsListProvider)
        ..invalidate(vaultDetailProvider(vault.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.entryType == 'deposit'
                  ? 'Aporte registrado em "${vault.name}"!'
                  : 'Retirada registrada em "${vault.name}"!',
            ),
            backgroundColor: AppColors.income,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vaultsAsync = ref.watch(vaultsListProvider);
    final currentUserId = ref.watch(currentUserProvider)?.id;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cofres'),
      ),
      floatingActionButton: _isGuest
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _createVault,
              icon: const Icon(Icons.add),
              label: const Text('Novo cofre'),
            ),
      body: _isGuest
          ? const _GuestVaultsNotice()
          : vaultsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
                      const SizedBox(height: 12),
                      Text(err.toString(), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: () => ref.invalidate(vaultsListProvider),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (vaults) {
                final totalAll = vaults.fold<double>(
                  0.0,
                  (sum, v) => sum + v.totalSaved,
                );
                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(vaultsListProvider);
                    await ref.read(vaultsListProvider.future);
                  },
                  child: vaults.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(24),
                          children: [
                            const SizedBox(height: 48),
                            Icon(
                              Icons.savings_outlined,
                              size: 72,
                              color: AppColors.primary.withOpacity(0.7),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Nenhum cofre ainda',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Crie um cofre compartilhado com seu parceiro(a) '
                              'para guardar dinheiro juntos, acompanhar quantos % '
                              'cada um guardou e ver em quanto tempo atingem a meta.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 20),
                            Center(
                              child: FilledButton.icon(
                                onPressed: _busy ? null : _createVault,
                                icon: const Icon(Icons.add),
                                label: const Text('Criar primeiro cofre'),
                              ),
                            ),
                          ],
                        )
                      : ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                          children: [
                            Card(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer
                                  .withOpacity(0.5),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 24,
                                      backgroundColor: AppColors.primary,
                                      child: const Icon(
                                        Icons.savings,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Total guardado nos cofres',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _currency.format(totalAll),
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '${vaults.length} ${vaults.length == 1 ? 'cofre' : 'cofres'}',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            for (final vault in vaults) ...[
                              _VaultCard(
                                vault: vault,
                                currentUserId: currentUserId,
                                currency: _currency,
                                onTap: () => context.push(
                                  '${RouteNames.vaults}/${vault.id}',
                                ),
                                onQuickDeposit: () => _quickDeposit(vault),
                              ),
                              const SizedBox(height: 12),
                            ],
                          ],
                        ),
                );
              },
            ),
    );
  }
}

class _VaultCard extends StatelessWidget {
  const _VaultCard({
    required this.vault,
    required this.currentUserId,
    required this.currency,
    required this.onTap,
    required this.onQuickDeposit,
  });

  final Vault vault;
  final String? currentUserId;
  final NumberFormat currency;
  final VoidCallback onTap;
  final VoidCallback onQuickDeposit;

  @override
  Widget build(BuildContext context) {
    final accent = Color(vault.color);
    final theme = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: accent.withOpacity(0.16),
                    foregroundColor: accent,
                    child: Icon(vaultIconData(vault.icon)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          vault.name,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 6,
                          children: [
                            _MiniBadge(
                              label: vault.isShared ? 'Casal' : 'Individual',
                              icon: vault.isShared ? Icons.people : Icons.person,
                              color: accent,
                            ),
                            _MiniBadge(
                              label: vault.periodType.label,
                              icon: Icons.calendar_today,
                              color: theme.colorScheme.secondary,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: onQuickDeposit,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Guardar'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Guardado ao todo', style: theme.textTheme.bodySmall),
                      Text(
                        currency.format(vault.totalSaved),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                  if (vault.hasTarget)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Meta: ${currency.format(vault.targetAmount)}',
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          '${(vault.progress * 100).toStringAsFixed(0)}%',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              if (vault.hasTarget) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: vault.progress,
                    minHeight: 8,
                    color: accent,
                    backgroundColor: accent.withOpacity(0.15),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      vault.isCompleted
                          ? Icons.emoji_events_outlined
                          : Icons.schedule_outlined,
                      size: 15,
                      color: vault.isCompleted ? Colors.green : Colors.grey,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        vault.formattedEstimation,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: vault.isCompleted ? Colors.green : null,
                          fontWeight: vault.isCompleted
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (vault.contributors.isNotEmpty) ...[
                const SizedBox(height: 12),
                _ContributorsMiniBar(
                  contributors: vault.contributors,
                  currentUserId: currentUserId,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ContributorsMiniBar extends StatelessWidget {
  const _ContributorsMiniBar({
    required this.contributors,
    required this.currentUserId,
  });

  final List<VaultContributor> contributors;
  final String? currentUserId;

  static const _palette = [
    Color(0xFF2D9CDB),
    Color(0xFF9B51E0),
    Color(0xFF27AE60),
    Color(0xFFF2994A),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 6,
            child: Row(
              children: [
                for (var i = 0; i < contributors.length; i++)
                  if (contributors[i].percentage > 0)
                    Expanded(
                      flex: (contributors[i].percentage * 10).round().clamp(1, 1000),
                      child: Container(
                        color: _palette[i % _palette.length],
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (var i = 0; i < contributors.length; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _palette[i % _palette.length],
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${contributors[i].userId == currentUserId ? 'Você' : contributors[i].username}: '
                    '${contributors[i].percentage.toStringAsFixed(0)}%',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _GuestVaultsNotice extends StatelessWidget {
  const _GuestVaultsNotice();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Card(
          color: Colors.orange.withOpacity(0.12),
          child: const Padding(
            padding: EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.info_outline, color: Colors.orange, size: 40),
                SizedBox(height: 12),
                Text(
                  'Cofres sincronizados requerem uma conta',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 8),
                Text(
                  'Você está no modo convidado (offline). Crie uma conta ou '
                  'entre com a sua conta para criar cofres compartilhados com '
                  'seu parceiro(a).',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
