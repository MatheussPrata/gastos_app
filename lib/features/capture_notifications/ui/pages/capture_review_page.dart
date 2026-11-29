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
    final enabledAsync = ref.watch(bankCaptureEnabledProvider);
    final accessAsync = ref.watch(bankNotificationAccessProvider);

    final enabled = enabledAsync.valueOrNull ?? false;
    final accessGranted = accessAsync.valueOrNull ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Capturas pendentes'),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync),
            tooltip: 'Sincronizar agora',
            onPressed: () => _sync(context, ref),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _sync(context, ref),
        child: capturesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Erro ao carregar: $e')),
          data: (captures) {
            if (!enabled || !accessGranted) {
              return _buildOnboarding(context, ref, enabled, accessGranted);
            }
            if (captures.isEmpty) {
              return _buildEmpty(context);
            }
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: captures.length,
              itemBuilder: (context, index) {
                final capture = captures[index];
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

  Future<void> _sync(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final inserted = await syncPendingBankNotifications(ref);
    messenger.showSnackBar(
      SnackBar(
          content: Text(
          inserted == 0
              ? 'Nenhuma nova captura encontrada'
              : '$inserted ${inserted == 1 ? 'captura' : 'capturas'} importada${inserted == 1 ? '' : 's'}',
        ),
      ),
    );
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
    if (transaction != null) {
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
    ref.invalidate(pendingCapturesProvider);
    ref.invalidate(pendingCapturesCountProvider);
  }

  Future<void> _discard(
    BuildContext context,
    WidgetRef ref,
    CapturedTransaction capture,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Descartar captura?'),
        content: Text('"${capture.description}" não será importada.'),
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

  Widget _buildEmpty(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check_circle_outline,
                        size: 64, color: AppColors.income),
                    SizedBox(height: 16),
                    Text(
                      'Nenhuma captura pendente',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Quando uma notificação bancária chegar, ela aparecerá aqui para revisão.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildOnboarding(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
    bool accessGranted,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.notifications_active_outlined,
                    size: 64,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Captura inteligente de notificações',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'O Kuanto pode ler automaticamente as notificações dos seus apps bancários e criar rascunhos de transações para você confirmar.\n\n'
                    '100% local e opcional: seus dados financeiros nunca saem do aparelho.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 24),
                  if (!enabled)
                    FilledButton.icon(
                      onPressed: () => ref
                          .read(bankCaptureEnabledProvider.notifier)
                          .setEnabled(true),
                      icon: const Icon(Icons.toggle_on),
                      label: const Text('Ativar captura bancária'),
                    )
                  else if (!accessGranted)
                    FilledButton.icon(
                      onPressed: () async {
                        await ref
                            .read(bankNotificationAccessProvider.notifier)
                            .openSettings();
                        await Future.delayed(const Duration(seconds: 1));
                        await ref
                            .read(bankNotificationAccessProvider.notifier)
                            .refresh();
                      },
                      icon: const Icon(Icons.settings),
                      label: const Text('Conceder acesso às notificações'),
                    )
                  else
                    const Text('Captura ativa e permissão concedida.'),
                ],
              ),
            ),
          ),
        );
      },
    );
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
                  CurrencyFormatter.formatWithSign(
                    capture.amount,
                    isExpense: capture.isExpense,
                  ),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: color,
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
                    onPressed: onConfirm,
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Confirmar'),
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
