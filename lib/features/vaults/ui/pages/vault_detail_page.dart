import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kuanto_app/core/theme/app_theme.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/vaults/models/vault_models.dart';
import 'package:kuanto_app/features/vaults/provider/vaults_provider.dart';
import 'package:kuanto_app/features/vaults/repository/vaults_repository.dart';
import 'package:kuanto_app/features/vaults/ui/widgets/vault_form_dialog.dart';

class VaultDetailPage extends ConsumerStatefulWidget {
  const VaultDetailPage({super.key, required this.vaultId});

  final String vaultId;

  @override
  ConsumerState<VaultDetailPage> createState() => _VaultDetailPageState();
}

class _VaultDetailPageState extends ConsumerState<VaultDetailPage> {
  final _currency = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final _dateFormat = DateFormat('dd/MM/yyyy');
  bool _busy = false;

  static const _contributorColors = [
    Color(0xFF2D9CDB),
    Color(0xFF9B51E0),
    Color(0xFF27AE60),
    Color(0xFFF2994A),
  ];

  Future<void> _addEntry(String initialType) async {
    final result =
        await showVaultEntryDialog(context, initialType: initialType);
    if (result == null) return;

    setState(() => _busy = true);
    try {
      await ref.read(vaultsRepositoryProvider).addEntry(
            vaultId: widget.vaultId,
            amount: result.amount,
            entryType: result.entryType,
            note: result.note,
          );
      ref
        ..invalidate(vaultDetailProvider(widget.vaultId))
        ..invalidate(vaultsListProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.entryType == 'deposit'
                  ? 'Valor guardado no cofre!'
                  : 'Retirada registrada!',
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

  Future<void> _editVault(Vault vault) async {
    final result = await showVaultFormDialog(
      context,
      initial: vault,
      hasPartner: vault.isShared,
    );
    if (result == null) return;

    setState(() => _busy = true);
    try {
      await ref.read(vaultsRepositoryProvider).updateVault(
            vault.id,
            name: result.name,
            description: result.description ?? '',
            periodType: result.periodType,
            targetAmount: result.targetAmount,
            clearTargetAmount: result.targetAmount == null,
            monthlyTarget: result.monthlyTarget,
            clearMonthlyTarget: result.monthlyTarget == null,
            color: result.color,
            icon: result.icon,
          );
      ref
        ..invalidate(vaultDetailProvider(widget.vaultId))
        ..invalidate(vaultsListProvider);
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

  Future<void> _deleteVault(Vault vault) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir cofre?'),
        content: Text(
          'O cofre "${vault.name}" e todos os seus lançamentos serão removidos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      await ref.read(vaultsRepositoryProvider).deleteVault(vault.id);
      ref.invalidate(vaultsListProvider);
      if (mounted) Navigator.of(context).pop();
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

  Future<void> _deleteEntry(VaultEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir lançamento?'),
        content: Text(
          'Remover ${entry.isWithdrawal ? 'retirada' : 'aporte'} de '
          '${_currency.format(entry.amount)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      await ref.read(vaultsRepositoryProvider).deleteEntry(
            vaultId: widget.vaultId,
            entryId: entry.id,
          );
      ref
        ..invalidate(vaultDetailProvider(widget.vaultId))
        ..invalidate(vaultsListProvider);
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

  String _formatMonthYear(DateTime dt) {
    final formatted = DateFormat('MMM/yyyy', 'pt_BR').format(dt.toLocal());
    return formatted;
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(vaultDetailProvider(widget.vaultId));
    final currentUserId = ref.watch(currentUserProvider)?.id;

    return detailAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Cofre')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Cofre')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(err.toString(), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: () =>
                      ref.invalidate(vaultDetailProvider(widget.vaultId)),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (vault) {
        final accent = Color(vault.color);
        final theme = Theme.of(context);

        return Scaffold(
          appBar: AppBar(
            title: Text(vault.name),
            actions: [
              IconButton(
                tooltip: 'Editar cofre / meta',
                icon: const Icon(Icons.edit_outlined),
                onPressed: _busy ? null : () => _editVault(vault),
              ),
              IconButton(
                tooltip: 'Excluir cofre',
                icon: const Icon(Icons.delete_outline),
                onPressed: _busy ? null : () => _deleteVault(vault),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(vaultDetailProvider(widget.vaultId));
              await ref.read(vaultDetailProvider(widget.vaultId).future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                // Card principal: Total + Meta + Estimativa
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 24,
                              backgroundColor: accent.withOpacity(0.16),
                              foregroundColor: accent,
                              child: Icon(vaultIconData(vault.icon), size: 26),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Total acumulado',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  Text(
                                    _currency.format(vault.totalSaved),
                                    style:
                                        theme.textTheme.headlineMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: accent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Chip(
                              label: Text(
                                vault.isShared ? 'Casal' : 'Individual',
                              ),
                              avatar: Icon(
                                vault.isShared ? Icons.people : Icons.person,
                                size: 16,
                              ),
                            ),
                          ],
                        ),
                        if (vault.description != null &&
                            vault.description!.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            vault.description!,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                        const SizedBox(height: 16),
                        if (vault.hasTarget) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Meta: ${_currency.format(vault.targetAmount)}',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${(vault.progress * 100).toStringAsFixed(1)}%',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: accent,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: vault.progress,
                              minHeight: 10,
                              color: accent,
                              backgroundColor: accent.withOpacity(0.15),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withOpacity(0.5),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                _InfoRow(
                                  icon: Icons.flag_outlined,
                                  label: 'Falta para a meta',
                                  value: _currency.format(vault.remainingAmount),
                                ),
                                const SizedBox(height: 6),
                                _InfoRow(
                                  icon: Icons.speed_outlined,
                                  label: 'Ritmo médio',
                                  value: vault.averageMonthlyPace != null
                                      ? '${_currency.format(vault.averageMonthlyPace)}/mês'
                                      : 'Aguardando aportes',
                                ),
                                const SizedBox(height: 6),
                                _InfoRow(
                                  icon: Icons.schedule_outlined,
                                  label: 'Tempo estimado',
                                  value: vault.estimatedCompletionDate != null &&
                                          !vault.isCompleted
                                      ? '${vault.formattedEstimation} (${_formatMonthYear(vault.estimatedCompletionDate!)})'
                                      : vault.formattedEstimation,
                                  highlight: true,
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _editVault(vault),
                            icon: const Icon(Icons.flag_outlined),
                            label: const Text(
                              'Adicionar meta e estimativa de prazo',
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed:
                                    _busy ? null : () => _addEntry('deposit'),
                                icon: const Icon(Icons.add),
                                label: const Text('Guardar dinheiro'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton.icon(
                              onPressed:
                                  _busy ? null : () => _addEntry('withdrawal'),
                              icon: const Icon(Icons.remove),
                              label: const Text('Retirar'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Card: Quem guardou quanto (%)
                Text(
                  'Participação no cofre',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: vault.contributors.isEmpty
                        ? const Text(
                            'Nenhum aporte registrado ainda. Quando vocês '
                            'lançarem valores, a porcentagem de cada um '
                            'aparecerá aqui.',
                          )
                        : Column(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: SizedBox(
                                  height: 12,
                                  child: Row(
                                    children: [
                                      for (var i = 0;
                                          i < vault.contributors.length;
                                          i++)
                                        if (vault.contributors[i].percentage > 0)
                                          Expanded(
                                            flex: (vault.contributors[i]
                                                        .percentage *
                                                    10)
                                                .round()
                                                .clamp(1, 1000),
                                            child: Container(
                                              color: _contributorColors[
                                                  i % _contributorColors.length],
                                            ),
                                          ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              for (var i = 0;
                                  i < vault.contributors.length;
                                  i++) ...[
                                _ContributorRow(
                                  contributor: vault.contributors[i],
                                  isMe: vault.contributors[i].userId ==
                                      currentUserId,
                                  color: _contributorColors[
                                      i % _contributorColors.length],
                                  currency: _currency,
                                ),
                                if (i < vault.contributors.length - 1)
                                  const Divider(height: 16),
                              ],
                            ],
                          ),
                  ),
                ),

                const SizedBox(height: 16),

                // Histórico de lançamentos
                Text(
                  'Histórico de lançamentos (${vault.entries.length})',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (vault.entries.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Nenhum lançamento neste cofre ainda.'),
                    ),
                  )
                else
                  Card(
                    child: Column(
                      children: [
                        for (var i = 0; i < vault.entries.length; i++) ...[
                          _EntryTile(
                            entry: vault.entries[i],
                            isMe: vault.entries[i].userId == currentUserId,
                            canDelete:
                                vault.entries[i].userId == currentUserId ||
                                    vault.createdBy == currentUserId,
                            currency: _currency,
                            dateFormat: _dateFormat,
                            onDelete: () => _deleteEntry(vault.entries[i]),
                          ),
                          if (i < vault.entries.length - 1)
                            const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 16, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Text(label, style: theme.textTheme.bodySmall),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: highlight ? FontWeight.bold : FontWeight.w600,
              color: highlight ? theme.colorScheme.primary : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _ContributorRow extends StatelessWidget {
  const _ContributorRow({
    required this.contributor,
    required this.isMe,
    required this.color,
    required this.currency,
  });

  final VaultContributor contributor;
  final bool isMe;
  final Color color;
  final NumberFormat currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: color.withOpacity(0.18),
          child: Text(
            contributor.username.isNotEmpty
                ? contributor.username[0].toUpperCase()
                : '?',
            style: TextStyle(color: color, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isMe ? '${contributor.username} (Você)' : contributor.username,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                currency.format(contributor.netAmount),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '${contributor.percentage.toStringAsFixed(1)}%',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.entry,
    required this.isMe,
    required this.canDelete,
    required this.currency,
    required this.dateFormat,
    required this.onDelete,
  });

  final VaultEntry entry;
  final bool isMe;
  final bool canDelete;
  final NumberFormat currency;
  final DateFormat dateFormat;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isDeposit = entry.isDeposit;
    final color = isDeposit ? AppColors.income : Colors.redAccent;
    final author = isMe ? 'Você' : entry.username;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withOpacity(0.14),
        foregroundColor: color,
        child: Icon(
          isDeposit ? Icons.arrow_upward : Icons.arrow_downward,
          size: 20,
        ),
      ),
      title: Text(
        '${isDeposit ? '+' : '-'} ${currency.format(entry.amount)}',
        style: TextStyle(fontWeight: FontWeight.bold, color: color),
      ),
      subtitle: Text(
        entry.note != null && entry.note!.isNotEmpty
            ? '$author • ${dateFormat.format(entry.date)}\n${entry.note}'
            : '$author • ${dateFormat.format(entry.date)}',
      ),
      isThreeLine: entry.note != null && entry.note!.isNotEmpty,
      trailing: canDelete
          ? IconButton(
              icon: const Icon(Icons.delete_outline, size: 20),
              tooltip: 'Excluir lançamento',
              onPressed: onDelete,
            )
          : null,
    );
  }
}
