import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kuanto_app/core/theme/app_theme.dart';
import 'package:kuanto_app/core/utils/formatters.dart';
import 'package:kuanto_app/features/credit_cards/models/credit_card_model.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/planning/ui/planning_ui_helpers.dart';

/// Timeline of upcoming invoices with a 6/12 month selector and a breakdown
/// between committed installments and other spending.
class InvoiceForecastTimeline extends ConsumerWidget {
  const InvoiceForecastTimeline({
    super.key,
    required this.cardId,
    required this.startMonth,
  });

  final String? cardId;
  final DateTime startMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final horizon = ref.watch(forecastHorizonProvider);
    final forecastAsync = ref.watch(cardForecastProvider(
      (cardId: cardId, startMonth: startMonth),
    ));

    return forecastAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (e, _) => Text('Erro ao calcular previsão: $e'),
      data: (forecastList) {
        final totalCommitted = forecastList.fold<double>(
          0.0,
          (sum, f) => sum + f.committedInstallments,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Total comprometido em parcelas (${horizon}m):',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ),
                Text(
                  CurrencyFormatter.format(totalCommitted),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.expense,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _HorizonSelector(
              value: horizon,
              onChanged: (value) {
                ref.read(forecastHorizonProvider.notifier).state = value;
              },
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 120,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: forecastList.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final item = forecastList[index];
                  return _ForecastCard(
                    item: item,
                    isCurrentMonth: index == 0,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HorizonSelector extends StatelessWidget {
  const _HorizonSelector({
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ChoiceChip(
          label: const Text('6 meses'),
          selected: value == 6,
          onSelected: (selected) {
            if (selected) onChanged(6);
          },
        ),
        const SizedBox(width: 8),
        ChoiceChip(
          label: const Text('12 meses'),
          selected: value == 12,
          onSelected: (selected) {
            if (selected) onChanged(12);
          },
        ),
      ],
    );
  }
}

class _ForecastCard extends StatelessWidget {
  const _ForecastCard({
    required this.item,
    required this.isCurrentMonth,
  });

  final InvoiceForecast item;
  final bool isCurrentMonth;

  @override
  Widget build(BuildContext context) {
    final total = item.effectiveTotal;
    final committed = item.committedInstallments;
    final other = item.otherSpent;
    final hasBreakdown = total > 0;
    final committedRatio = hasBreakdown ? (committed / total).clamp(0.0, 1.0) : 0.0;

    return Container(
      width: 150,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isCurrentMonth
            ? AppColors.primary.withOpacity(0.08)
            : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCurrentMonth ? AppColors.primary : Colors.grey.shade300,
          width: isCurrentMonth ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                planningMonthLabel(item.month),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isCurrentMonth ? AppColors.primary : Colors.black87,
                ),
              ),
              if (item.isPaid)
                const Icon(Icons.check_circle, size: 14, color: AppColors.income),
            ],
          ),
          Text(
            CurrencyFormatter.format(total),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: total > 0 ? AppColors.expense : Colors.grey,
            ),
          ),
          if (hasBreakdown) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Row(
                children: [
                  Flexible(
                    flex: (committedRatio * 1000).round(),
                    child: Container(height: 8, color: AppColors.expense),
                  ),
                  Flexible(
                    flex: ((1 - committedRatio) * 1000).round(),
                    child: Container(height: 8, color: Colors.blueGrey.shade300),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _MiniLegend(
                  color: AppColors.expense,
                  label: CurrencyFormatter.format(committed),
                ),
                _MiniLegend(
                  color: Colors.blueGrey.shade300,
                  label: CurrencyFormatter.format(other),
                ),
              ],
            ),
          ] else ...[
            Text(
              item.transactionCount > 0
                  ? '${item.transactionCount} lançamentos'
                  : 'Sem lançamentos',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: item.isPaid
                  ? Colors.green.shade50
                  : Colors.orange.shade50,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: item.isPaid
                    ? Colors.green.shade200
                    : Colors.orange.shade200,
              ),
            ),
            child: Text(
              item.isPaid ? 'Paga' : 'Aberta',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: item.isPaid
                    ? Colors.green.shade800
                    : Colors.orange.shade800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniLegend extends StatelessWidget {
  const _MiniLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 10, color: Colors.grey.shade700),
        ),
      ],
    );
  }
}
