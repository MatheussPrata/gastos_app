import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gastos_app/core/database/app_database.dart' as db;
import 'package:gastos_app/core/theme/app_theme.dart';
import 'package:gastos_app/core/utils/formatters.dart';
import 'package:gastos_app/features/credit_cards/models/credit_card_model.dart';
import 'package:gastos_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:gastos_app/features/credit_cards/services/credit_card_installment_advance_service.dart';
import 'package:gastos_app/features/dashboard/provider/monthly_spending_forecast_provider.dart';
import 'package:gastos_app/features/transactions/provider/transactions_provider.dart';

/// Bottom sheet that lets the user advance future installments of an
/// installment group into the invoice cycle of [invoiceMonth].
class AdvanceInstallmentsBottomSheet extends ConsumerStatefulWidget {
  const AdvanceInstallmentsBottomSheet({
    super.key,
    required this.card,
    required this.invoiceMonth,
    required this.transaction,
  });

  final CreditCardItem card;
  final DateTime invoiceMonth;
  final db.Transaction transaction;

  @override
  ConsumerState<AdvanceInstallmentsBottomSheet> createState() =>
      _AdvanceInstallmentsBottomSheetState();
}

class _AdvanceInstallmentsBottomSheetState
    extends ConsumerState<AdvanceInstallmentsBottomSheet> {
  late final CreditCardInstallmentAdvanceService _service;
  List<db.Transaction> _futureInstallments = [];
  int _countToAdvance = 1;
  bool _loading = true;
  bool _advancing = false;

  @override
  void initState() {
    super.initState();
    _service = CreditCardInstallmentAdvanceService();
    _loadFutureInstallments();
  }

  Future<void> _loadFutureInstallments() async {
    final installments = await _service.getAdvanceableInstallments(
      widget.transaction.installmentGroupId!,
      targetInvoiceMonth: widget.invoiceMonth,
      closingDay: widget.card.closingDay,
    );

    if (mounted) {
      setState(() {
        _futureInstallments = installments;
        _countToAdvance = installments.isEmpty ? 0 : 1;
        _loading = false;
      });
    }
  }

  double get _previewTotal {
    final count = _countToAdvance.clamp(0, _futureInstallments.length);
    return _futureInstallments
        .take(count)
        .fold<double>(0.0, (sum, tx) => sum + tx.amount);
  }

  Future<void> _confirm() async {
    if (_countToAdvance <= 0 || _futureInstallments.isEmpty) return;

    setState(() => _advancing = true);
    try {
      await _service.advanceInstallments(
        installmentGroupId: widget.transaction.installmentGroupId!,
        count: _countToAdvance,
        targetInvoiceMonth: widget.invoiceMonth,
        closingDay: widget.card.closingDay,
      );

      if (mounted) {
        _invalidateProviders();
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _advancing = false);
      }
    }
  }

  void _invalidateProviders() {
    final cardId = widget.card.id;
    final month = widget.invoiceMonth;
    ref
      ..invalidate(cardTransactionsProvider((cardId: cardId, month: month)))
      ..invalidate(cardSpentForMonthProvider((cardId: cardId, month: month)))
      ..invalidate(cardCategorySpendingProvider(
        (cardId: cardId, month: month),
      ))
      ..invalidate(cardForecastProvider(
        (cardId: cardId, startMonth: month),
      ))
      ..invalidate(allCardsTransactionsProvider(month))
      ..invalidate(cardsWithSpentProvider(month))
      ..invalidate(monthTransactionsProvider)
      ..invalidate(monthlySpendingForecastProvider);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Adiantar Parcelas',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${widget.transaction.description}\n'
                'Parcela atual: ${widget.transaction.installmentNumber}/${widget.transaction.totalInstallments}',
                style: TextStyle(color: Colors.grey.shade700),
              ),
              const SizedBox(height: 20),
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else if (_futureInstallments.isEmpty)
                const _EmptyState()
              else ...[
                Text(
                  'Parcelas futuras disponíveis: ${_futureInstallments.length}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text('Quantidade:'),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Slider(
                        value: _countToAdvance.toDouble(),
                        min: 1,
                        max: _futureInstallments.length.toDouble(),
                        divisions: _futureInstallments.length - 1,
                        label: _countToAdvance.toString(),
                        onChanged: (value) {
                          setState(() => _countToAdvance = value.round());
                        },
                      ),
                    ),
                    Text(
                      '$_countToAdvance',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.expense.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.expense.withOpacity(0.3)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total a adiantar para esta fatura:',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        CurrencyFormatter.format(_previewTotal),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.expense,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _advancing ? null : _confirm,
                    icon: _advancing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.fast_forward),
                    label: Text(
                      _advancing
                          ? 'Adiantando...'
                          : 'Adiantar $_countToAdvance parcela${_countToAdvance == 1 ? '' : 's'}',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline, color: Colors.grey),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Não há parcelas futuras deste grupo para adiantar.',
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows the advance-installments bottom sheet.
void showAdvanceInstallmentsBottomSheet({
  required BuildContext context,
  required CreditCardItem card,
  required DateTime invoiceMonth,
  required db.Transaction transaction,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => AdvanceInstallmentsBottomSheet(
      card: card,
      invoiceMonth: invoiceMonth,
      transaction: transaction,
    ),
  );
}
