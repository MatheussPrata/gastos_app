import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:gastos_app/core/router/app_router.dart';
import 'package:gastos_app/core/theme/app_theme.dart';
import 'package:gastos_app/core/utils/formatters.dart';
import 'package:gastos_app/features/insights/models/insights_models.dart';
import 'package:gastos_app/features/insights/provider/insights_provider.dart';

/// Smart dashboard card that surfaces spending anomalies and forgotten
/// subscriptions. Renders nothing when there is nothing worth showing.
class InsightsCard extends ConsumerWidget {
  const InsightsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insights = ref.watch(dashboardInsightsProvider).valueOrNull;
    if (insights == null || insights.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.auto_awesome_outlined,
                  size: 20,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Insights',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (insights.anomalies.isNotEmpty) ...[
              const SizedBox(height: 12),
              _sectionTitle(theme, 'Gastos fora do padrão'),
              for (var i = 0; i < insights.anomalies.length; i++) ...[
                if (i > 0) const Divider(height: 12),
                _AnomalyTile(anomaly: insights.anomalies[i]),
              ],
            ],
            if (insights.forgottenSubscriptions.isNotEmpty) ...[
              const SizedBox(height: 12),
              _sectionTitle(theme, 'Assinaturas esquecidas'),
              for (var i = 0;
                  i < insights.forgottenSubscriptions.length;
                  i++) ...[
                if (i > 0) const Divider(height: 12),
                _SubscriptionTile(
                  subscription: insights.forgottenSubscriptions[i],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _AnomalyTile extends ConsumerWidget {
  const _AnomalyTile({required this.anomaly});

  final SpendingAnomaly anomaly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final percent = anomaly.percentAboveBaseline.round();
    final severityColor = anomaly.severity == AnomalySeverity.critical
        ? AppColors.expense
        : AppColors.warning;

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => unawaited(
        context.push(
          RouteNames.transactions,
          extra: {
            'categoryId': anomaly.categoryId,
            'categoryName': anomaly.categoryName,
          },
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Color(anomaly.categoryColor),
              child: const Icon(
                Icons.trending_up,
                size: 18,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${anomaly.categoryName} está $percent% acima da sua média',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Projeção ${CurrencyFormatter.format(anomaly.projectedSpend)} '
                    '• média ${CurrencyFormatter.format(anomaly.baselineAverage)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: severityColor.withAlpha(24),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      anomaly.severity == AnomalySeverity.critical
                          ? 'Crítico'
                          : 'Atenção',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: severityColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Dispensar alerta',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => unawaited(
                ref
                    .read(insightsDismissalsProvider.notifier)
                    .dismissAnomaly(anomaly),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubscriptionTile extends ConsumerWidget {
  const _SubscriptionTile({required this.subscription});

  final ForgottenSubscription subscription;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.primary.withAlpha(24),
                child: const Icon(
                  Icons.autorenew,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      subscription.suggestedName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${CurrencyFormatter.format(subscription.averageAmount)}/mês '
                      '• ${subscription.occurrences} meses '
                      '• dia ${subscription.estimatedDayOfMonth}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Ignorar',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => unawaited(
                  ref
                      .read(insightsDismissalsProvider.notifier)
                      .dismissSubscription(subscription),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => unawaited(
                context.push(
                  RouteNames.recurringForm,
                  extra: {
                    'isEditing': false,
                    'description': subscription.suggestedName,
                    'amount': subscription.averageAmount,
                    'dayOfMonth': subscription.estimatedDayOfMonth,
                    'categoryId': subscription.categoryId,
                    'creditCardId': subscription.creditCardId,
                  },
                ),
              ),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Criar recorrente'),
            ),
          ),
        ],
      ),
    );
  }
}
