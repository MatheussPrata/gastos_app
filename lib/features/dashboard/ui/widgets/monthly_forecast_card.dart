import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kuanto_app/core/utils/formatters.dart';
import 'package:kuanto_app/features/dashboard/models/monthly_spending_forecast.dart';
import 'package:kuanto_app/features/dashboard/provider/monthly_spending_forecast_provider.dart';

/// Card that shows how much the user can still spend per day until the end of
/// the month, with an expandable breakdown of the calculation.
class MonthlyForecastCard extends ConsumerWidget {
  const MonthlyForecastCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final forecastAsync = ref.watch(monthlySpendingForecastProvider);

    return forecastAsync.when(
      data: (forecast) => _ForecastContent(forecast: forecast),
      loading: () => const Card(
        margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (error, _) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Erro ao calcular previsão: $error'),
        ),
      ),
    );
  }
}

class _ForecastContent extends StatefulWidget {
  const _ForecastContent({required this.forecast});

  final MonthSpendingForecast forecast;

  @override
  State<_ForecastContent> createState() => _ForecastContentState();
}

class _ForecastContentState extends State<_ForecastContent> {
  bool _expanded = false;

  String _formatSafe(double value) =>
      CurrencyFormatter.format(value.isFinite ? value : 0.0);

  @override
  Widget build(BuildContext context) {
    final forecast = widget.forecast;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final accentColor = forecast.isOverBudget || forecast.dailySafeLimit < 0
        ? colorScheme.error
        : colorScheme.primary;

    final title = forecast.isPastMonth
        ? 'Mês encerrado'
        : 'Quanto posso gastar por dia';

    final headlineValue = forecast.isPastMonth
        ? _formatSafe(forecast.availableForRestOfMonth)
        : _formatSafe(forecast.dailySafeLimit);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _expanded = !_expanded),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            headlineValue,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: accentColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        _buildSubtitle(colorScheme),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
              if (_expanded) ...[
                const SizedBox(height: 12),
                Divider(color: colorScheme.outlineVariant),
                const SizedBox(height: 8),
                _DetailRow(
                  label: 'Receitas previstas',
                  value: forecast.expectedIncome,
                  colorScheme: colorScheme,
                  isIncome: true,
                ),
                _DetailRow(
                  label: 'Gastos (fora cartão)',
                  value: forecast.nonCardSpentSoFar,
                  colorScheme: colorScheme,
                ),
                if (forecast.openInvoicesTotal > 0)
                  _DetailRow(
                    label: 'Faturas abertas',
                    value: forecast.openInvoicesTotal,
                    colorScheme: colorScheme,
                    subItems: forecast.openInvoices
                        .map(
                          (i) => _SubItem(
                            label: i.cardName,
                            value: i.amount,
                          ),
                        )
                        .toList(),
                  ),
                if (forecast.paidInvoicesTotal > 0)
                  _DetailRow(
                    label: 'Faturas pagas (não duplicadas)',
                    value: forecast.paidInvoicesTotal,
                    colorScheme: colorScheme,
                  ),
                if (forecast.pendingRecurringExpenses > 0)
                  _DetailRow(
                    label: 'Recorrentes pendentes',
                    value: forecast.pendingRecurringExpenses,
                    colorScheme: colorScheme,
                  ),
                if (forecast.reserveAmount > 0)
                  _DetailRow(
                    label: 'Meta / Reserva',
                    value: forecast.reserveAmount,
                    colorScheme: colorScheme,
                  ),
                const SizedBox(height: 8),
                _DetailRow(
                  label: 'Total comprometido',
                  value: forecast.totalCommitted,
                  colorScheme: colorScheme,
                  isTotal: true,
                ),
                _DetailRow(
                  label: 'Disponível no mês',
                  value: forecast.availableForRestOfMonth,
                  colorScheme: colorScheme,
                  isTotal: true,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubtitle(ColorScheme colorScheme) {
    final forecast = widget.forecast;
    if (forecast.isPastMonth) {
      return Text(
        'Saldo final: ${_formatSafe(forecast.availableForRestOfMonth)}',
        style: TextStyle(
          fontSize: 13,
          color: colorScheme.onSurfaceVariant,
        ),
      );
    }

    final daysText =
        '${forecast.daysRemaining} ${forecast.daysRemaining == 1 ? 'dia restante' : 'dias restantes'}';

    if (forecast.isOverBudget || forecast.availableForRestOfMonth < 0) {
      return Text(
        'Saldo livre: ${_formatSafe(forecast.availableForRestOfMonth)} · $daysText',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: colorScheme.error,
        ),
      );
    }

    return Text(
      'Saldo livre: ${_formatSafe(forecast.availableForRestOfMonth)} · $daysText',
      style: TextStyle(
        fontSize: 13,
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    required this.colorScheme,
    this.isIncome = false,
    this.isTotal = false,
    this.subItems,
  });

  final String label;
  final double value;
  final ColorScheme colorScheme;
  final bool isIncome;
  final bool isTotal;
  final List<_SubItem>? subItems;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: isTotal ? 14 : 13,
                    fontWeight: isTotal ? FontWeight.w600 : FontWeight.normal,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                CurrencyFormatter.format(value.isFinite ? value : 0.0),
                style: TextStyle(
                  fontSize: isTotal ? 14 : 13,
                  fontWeight: isTotal ? FontWeight.w600 : FontWeight.w500,
                  color: isIncome
                      ? colorScheme.primary
                      : (value < 0 ? colorScheme.error : colorScheme.onSurface),
                ),
              ),
            ],
          ),
          if (subItems != null && subItems!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: subItems!
                    .map(
                      (item) => Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '· ${item.label}',
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            CurrencyFormatter.format(item.value),
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _SubItem {
  const _SubItem({required this.label, required this.value});

  final String label;
  final double value;
}
