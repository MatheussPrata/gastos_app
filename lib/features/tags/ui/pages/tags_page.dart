import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/core/utils/formatters.dart';
import 'package:kuanto_app/core/widgets/empty_state.dart';
import 'package:kuanto_app/features/tags/models/tag_models.dart';
import 'package:kuanto_app/features/tags/provider/tags_provider.dart';
import 'package:kuanto_app/features/tags/ui/widgets/tag_form_sheet.dart';
import 'package:kuanto_app/features/tags/utils/tag_icons.dart';

/// Gerencia tags, centros de custo e viagens com resumo de gastos.
class TagsPage extends ConsumerStatefulWidget {
  const TagsPage({super.key});

  @override
  ConsumerState<TagsPage> createState() => _TagsPageState();
}

class _TagsPageState extends ConsumerState<TagsPage> {
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final summariesAsync = _showArchived
        ? ref.watch(tagSummariesIncludingArchivedProvider)
        : ref.watch(tagSummariesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tags / Viagens'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Nova tag',
            onPressed: () => showTagFormSheet(context, ref),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterBar(summariesAsync),
          Expanded(
            child: summariesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) =>
                  Center(child: Text('Erro ao carregar tags: $error')),
              data: (summaries) {
                if (summaries.isEmpty) {
                  return Center(
                    child: EmptyState(
                      icon: _showArchived
                          ? Icons.archive_outlined
                          : Icons.sell_outlined,
                      title: 'Nenhuma tag por aqui',
                      message: _showArchived
                          ? 'Você ainda não arquivou nenhuma tag.'
                          : 'Crie tags, centros de custo ou viagens para '
                              'agrupar e acompanhar seus gastos.',
                      actionLabel: _showArchived ? null : 'Criar tag',
                      onAction: _showArchived
                          ? null
                          : () => showTagFormSheet(context, ref),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 4, bottom: 96),
                  itemCount: summaries.length,
                  itemBuilder: (context, index) {
                    return _TagCard(
                      summary: summaries[index],
                      onOpen: _openTag,
                      onEdit: _editTag,
                      onToggleArchive: _toggleArchive,
                      onDelete: _confirmDelete,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        tooltip: 'Nova tag',
        onPressed: () => showTagFormSheet(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Nova tag'),
      ),
    );
  }

  Widget _buildFilterBar(AsyncValue<List<TagSummary>> async) {
    final count = async.maybeWhen(data: (list) => list.length, orElse: () => 0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('Ativas'),
            selected: !_showArchived,
            onSelected: (_) => setState(() => _showArchived = false),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: const Text('Com arquivadas'),
            selected: _showArchived,
            onSelected: (_) => setState(() => _showArchived = true),
          ),
          const Spacer(),
          Text(
            '$count ${count == 1 ? 'tag' : 'tags'}',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  void _openTag(TagSummary summary) {
    context.push(
      RouteNames.transactions,
      extra: {
        'tagId': summary.tag.id,
        'tagName': _tagDisplayName(summary.tag),
      },
    );
  }

  Future<void> _editTag(TagModel tag) async {
    await showTagFormSheet(context, ref, tag: tag);
    if (!mounted) return;
    ref.invalidate(tagSummariesProvider);
    ref.invalidate(tagSummariesIncludingArchivedProvider);
  }

  Future<void> _toggleArchive(TagModel tag) async {
    final messenger = ScaffoldMessenger.of(context);
    final archive = !tag.isArchived;
    try {
      await ref
          .read(tagsProvider.notifier)
          .setArchived(tag.id, archived: archive);
      ref.invalidate(tagSummariesProvider);
      ref.invalidate(tagSummariesIncludingArchivedProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(archive ? 'Tag arquivada.' : 'Tag desarquivada.'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Não foi possível atualizar: $e')),
      );
    }
  }

  Future<void> _confirmDelete(TagModel tag) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Excluir "${tag.name}"?'),
        content: const Text(
          'Os lançamentos vinculados continuarão existindo, mas ficarão sem '
          'tag.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(tagsProvider.notifier).delete(tag.id);
      ref.invalidate(tagSummariesProvider);
      ref.invalidate(tagSummariesIncludingArchivedProvider);
      messenger.showSnackBar(
        const SnackBar(content: Text('Tag excluída.')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Não foi possível excluir: $e')),
      );
    }
  }
}

class _TagCard extends StatelessWidget {
  const _TagCard({
    required this.summary,
    required this.onOpen,
    required this.onEdit,
    required this.onToggleArchive,
    required this.onDelete,
  });

  final TagSummary summary;
  final ValueChanged<TagSummary> onOpen;
  final ValueChanged<TagModel> onEdit;
  final ValueChanged<TagModel> onToggleArchive;
  final ValueChanged<TagModel> onDelete;

  TagModel get tag => summary.tag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = Color(tag.color);
    final period = _periodLabel(tag);
    final hasIncome = summary.totalIncome > 0;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onOpen(summary),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: color.withAlpha(38),
                    child: Icon(tagIcon(tag.icon), color: color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _tagDisplayName(tag),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _KindChip(kind: tag.kind, color: color),
                            if (tag.isArchived) ...[
                              const SizedBox(width: 6),
                              const _ArchivedBadge(),
                            ],
                          ],
                        ),
                        if (period != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            period,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Ações',
                    icon: Icon(
                      Icons.more_vert,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onSelected: (value) {
                      switch (value) {
                        case 'edit':
                          onEdit(tag);
                          break;
                        case 'archive':
                          onToggleArchive(tag);
                          break;
                        case 'delete':
                          onDelete(tag);
                          break;
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: _MenuRow(
                          icon: Icons.edit_outlined,
                          label: 'Editar',
                        ),
                      ),
                      PopupMenuItem(
                        value: 'archive',
                        child: _MenuRow(
                          icon: tag.isArchived
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                          label: tag.isArchived ? 'Desarquivar' : 'Arquivar',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: _MenuRow(
                          icon: Icons.delete_outline,
                          label: 'Excluir',
                          color: Colors.red,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  children: [
                    _Metric(
                      label: 'Total gasto',
                      value: CurrencyFormatter.format(summary.totalExpenses),
                      color: theme.colorScheme.error,
                    ),
                    if (hasIncome)
                      _Metric(
                        label: 'Saldo',
                        value: CurrencyFormatter.format(summary.balance),
                        color: summary.balance < 0
                            ? theme.colorScheme.error
                            : theme.colorScheme.primary,
                      ),
                    _Metric(
                      label: 'Lançamentos',
                      value: '${summary.transactionCount}',
                    ),
                  ],
                ),
              ),
              if (summary.topCategoryName != null &&
                  summary.topCategoryName!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.category_outlined,
                      size: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Categoria principal: ${summary.topCategoryName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String? _periodLabel(TagModel tag) {
    final start = tag.startDate;
    final end = tag.endDate;
    if (start == null && end == null) return null;
    final startLabel =
        start == null ? '' : DateFormatter.formatDayMonthYear(start);
    final endLabel = end == null ? '' : DateFormatter.formatDayMonthYear(end);
    if (start != null && end != null) return '$startLabel – $endLabel';
    if (start != null) return 'A partir de $startLabel';
    return 'Até $endLabel';
  }
}

String _tagDisplayName(TagModel tag) {
  if (tag.kind == 'cost_center') return tag.name;
  return tag.name.startsWith('#') ? tag.name : '#${tag.name}';
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({required this.kind, required this.color});

  final String kind;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        tagKindLabel(kind),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _ArchivedBadge extends StatelessWidget {
  const _ArchivedBadge();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.onSurface.withOpacity(0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'Arquivada',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: color)),
      ],
    );
  }
}
