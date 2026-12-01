import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:gastos_app/core/router/app_router.dart';
import 'package:gastos_app/core/theme/app_theme.dart';
import 'package:gastos_app/core/utils/formatters.dart';
import 'package:gastos_app/features/auth/provider/auth_provider.dart';
import 'package:gastos_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:gastos_app/features/capture_notifications/provider/captured_transactions_provider.dart';

class CaptureReviewPage extends ConsumerWidget {
  const CaptureReviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final capturesAsync = ref.watch(pendingCapturesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Comprovantes compartilhados'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Atualizar lista',
            onPressed: () => _refresh(ref),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => _refresh(ref),
        child: capturesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Erro ao carregar: $e')),
          data: (captures) {
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: captures.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    children: [
                      _buildAutoCaptureBanner(context, ref),
                      _buildInstructionsCard(context, ref),
                    ],
                  );
                }
                final capture = captures[index - 1];
                return _CaptureCard(
                  capture: capture,
                  onConfirm: () => _confirm(context, ref, capture),
                  onEdit: () => _edit(context, ref, capture),
                  onDiscard: () => _discard(context, ref, capture),
                );
              },
            );
          },
        ),
      ),
    );
  }

  void _refresh(WidgetRef ref) {
    ref.invalidate(pendingCapturesProvider);
    ref.invalidate(pendingCapturesCountProvider);
  }

  Future<void> _confirm(
    BuildContext context,
    WidgetRef ref,
    CapturedTransaction capture,
  ) async {
    final userId = ref.read(currentUserProvider)?.id ?? 'guest';
    final messenger = ScaffoldMessenger.of(context);
    final transaction = await confirmCapturedTransaction(
      ref,
      capture: capture,
      userId: userId,
    );
    if (transaction != null && context.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${capture.isExpense ? 'Gasto' : 'Receita'} confirmado: ${capture.description}',
          ),
        ),
      );
    }
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    CapturedTransaction capture,
  ) async {
    await context.push(
      RouteNames.transactionForm,
      extra: {
        'isEditing': false,
        'isExpense': capture.isExpense,
        'capturedTransaction': capture,
      },
    );
    _refresh(ref);
  }

  Future<void> _discard(
    BuildContext context,
    WidgetRef ref,
    CapturedTransaction capture,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Descartar comprovante?'),
        content: Text('"${capture.description}" não será importado.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await discardCapturedTransaction(ref, captureId: capture.id);
    }
  }

  Widget _buildAutoCaptureBanner(BuildContext context, WidgetRef ref) {
    final enabledAsync = ref.watch(notificationListenerEnabledProvider);
    final isEnabled = enabledAsync.valueOrNull ?? false;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: isEnabled
          ? AppColors.income.withOpacity(0.08)
          : AppColors.warning.withOpacity(0.1),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(
              isEnabled ? Icons.check_circle_outline : Icons.notifications_off_outlined,
              color: isEnabled ? AppColors.income : AppColors.warning,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEnabled
                        ? 'Captura automática em segundo plano ativa'
                        : 'Captura automática em segundo plano inativa',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isEnabled
                        ? 'Notificações bancárias serão convertidas em rascunhos.'
                        : 'Conceda acesso às notificações para capturar gastos automaticamente.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (!isEnabled)
              TextButton(
                onPressed: () async {
                  await ref
                      .read(notificationListenerChannelServiceProvider)
                      .openSettings();
                  ref.invalidate(notificationListenerEnabledProvider);
                },
                child: const Text('Ativar'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInstructionsCard(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.share_outlined, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Como usar',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'No app do seu banco, toque em Compartilhar comprovante → Kuanto. '
              'O app cria um rascunho automático para você confirmar com 1 toque.',
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _showPasteDialog(context, ref),
                icon: const Icon(Icons.content_paste),
                label: const Text('Colar comprovante'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPasteDialog(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Colar comprovante'),
        content: TextField(
          controller: controller,
          maxLines: 6,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText:
                'Cole aqui o texto do comprovante, Pix ou transferência...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Criar rascunho'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final text = controller.text.trim();
    if (text.isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);
    final saved = await ingestSharedContent(ref, text: text);

    if (!context.mounted) return;
    if (saved != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            saved.amount > 0
                ? 'Rascunho criado: ${saved.description}'
                : 'Rascunho criado. Informe o valor para continuar.',
          ),
        ),
      );
    } else {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Não foi possível identificar dados no comprovante.'),
        ),
      );
    }
  }
}

class _CaptureCard extends StatelessWidget {
  const _CaptureCard({
    required this.capture,
    required this.onConfirm,
    required this.onEdit,
    required this.onDiscard,
  });

  final CapturedTransaction capture;
  final VoidCallback onConfirm;
  final VoidCallback onEdit;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final color = capture.isExpense ? AppColors.expense : AppColors.income;
    final paymentLabel = capture.paymentMethod?.isNotEmpty == true
        ? capture.paymentMethod!
        : 'Método não identificado';
    final hasValue = capture.amount > 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    capture.bankName,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  hasValue
                      ? CurrencyFormatter.formatWithSign(
                          capture.amount,
                          isExpense: capture.isExpense,
                        )
                      : 'Valor não identificado',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: hasValue ? color : Colors.grey,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              capture.description,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$paymentLabel • ${DateFormatter.formatDateTime(capture.transactionDate)}',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            if (capture.suggestedCategoryId != null) ...[
              const SizedBox(height: 8),
              Text(
                'Categoria sugerida',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: hasValue ? onConfirm : onEdit,
                    icon: Icon(hasValue ? Icons.check : Icons.edit, size: 18),
                    label: Text(hasValue ? 'Confirmar' : 'Completar'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Editar',
                  onPressed: onEdit,
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Descartar',
                  onPressed: onDiscard,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
