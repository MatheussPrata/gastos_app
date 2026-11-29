import 'package:drift/drift.dart';

import 'package:gastos_app/core/database/app_database.dart' as db;
import 'package:gastos_app/features/credit_cards/repository/credit_cards_repository.dart';
import 'package:gastos_app/features/dashboard/models/monthly_spending_forecast.dart';
import 'package:gastos_app/features/planning/models/planning_models.dart';
import 'package:gastos_app/features/planning/repository/planning_repository.dart';
import 'package:gastos_app/features/recurring/models/recurring_models.dart';
import 'package:gastos_app/features/recurring/repository/recurring_repository.dart';

/// Pure, testable service that calculates how much can still be spent per day
/// for a given month.
class MonthlySpendingForecastService {
  MonthlySpendingForecastService({
    required db.AppDatabase database,
    PlanningRepository? planningRepository,
    CreditCardsRepository? creditCardsRepository,
    RecurringRepository? recurringRepository,
  })  : _db = database,
        _planningRepository = planningRepository ??
            PlanningRepository(database: database),
        _creditCardsRepository = creditCardsRepository ??
            CreditCardsRepository(database: database),
        _recurringRepository =
            recurringRepository ?? RecurringRepository(database: database);

  final db.AppDatabase _db;
  final PlanningRepository _planningRepository;
  final CreditCardsRepository _creditCardsRepository;
  final RecurringRepository _recurringRepository;

  /// Calculates the spending forecast for [month].
  ///
  /// [now] is used to determine whether the month is past/current/future and
  /// to compute the number of remaining days. It defaults to [DateTime.now].
  Future<MonthSpendingForecast> calculate(
    DateTime month, {
    DateTime? now,
  }) async {
    final reference = _normalizeMonth(month);
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);

    final isPastMonth = reference.isBefore(_normalizeMonth(today));
    final isFutureMonth = reference.isAfter(_normalizeMonth(today));
    final isCurrentMonth = !isPastMonth && !isFutureMonth;

    final totalDaysInMonth = DateTime(reference.year, reference.month + 1, 0).day;

    final plan = await _planningRepository.getPlanForMonth(
      reference,
      scope: BudgetScope.individual,
    );

    final actualIncomeSoFar = await _planningRepository.getActualIncomeForMonth(
      reference,
      scope: BudgetScope.individual,
    );

    final expectedIncome = plan == null
        ? actualIncomeSoFar
        : _max(
            plan.effectiveIncome(actualIncomeSoFar),
            actualIncomeSoFar,
          );

    final nonCardSpentSoFar = await _nonCardSpentSoFar(reference);

    final openInvoices = <OpenInvoiceSummary>[];
    var openInvoicesTotal = 0.0;
    var paidInvoicesTotal = 0.0;

    final cards = await _creditCardsRepository.getCreditCards();
    for (final card in cards) {
      final spent = await _creditCardsRepository.getCardSpentForMonth(
        card.id,
        reference,
      );
      final invoiceTotal = await _creditCardsRepository.getCardInvoiceAmount(
        card.id,
        reference,
      );
      final effectiveTotal = invoiceTotal > spent ? invoiceTotal : spent;
      final isPaid = await _creditCardsRepository.isInvoicePaid(
        card.id,
        reference,
      );

      if (effectiveTotal <= 0) continue;

      if (!isPaid) {
        openInvoicesTotal += effectiveTotal;
        openInvoices.add(
          OpenInvoiceSummary(
            cardId: card.id,
            cardName: card.displayName,
            amount: effectiveTotal,
          ),
        );
      } else {
        final hasPaymentTx = await _hasCardInvoicePaymentTransaction(
          card.id,
          reference,
        );
        if (!hasPaymentTx) {
          paidInvoicesTotal += effectiveTotal;
        }
      }
    }

    final pendingRecurringExpenses = await _pendingRecurringExpenses(
      reference,
      today: today,
      isCurrentMonth: isCurrentMonth,
    );

    final reserveAmount = plan?.reserveAmount ?? 0.0;

    final totalCommitted = nonCardSpentSoFar +
        openInvoicesTotal +
        paidInvoicesTotal +
        pendingRecurringExpenses +
        reserveAmount;

    final availableForRestOfMonth = expectedIncome - totalCommitted;

    final daysRemaining = _calculateDaysRemaining(
      isPastMonth: isPastMonth,
      isFutureMonth: isFutureMonth,
      isCurrentMonth: isCurrentMonth,
      totalDaysInMonth: totalDaysInMonth,
      today: today,
    );

    final dailySafeLimit = daysRemaining > 0
        ? availableForRestOfMonth / daysRemaining
        : 0.0;

    return MonthSpendingForecast(
      month: reference,
      expectedIncome: expectedIncome,
      actualIncomeSoFar: actualIncomeSoFar,
      nonCardSpentSoFar: nonCardSpentSoFar,
      openInvoicesTotal: openInvoicesTotal,
      paidInvoicesTotal: paidInvoicesTotal,
      pendingRecurringExpenses: pendingRecurringExpenses,
      reserveAmount: reserveAmount,
      totalCommitted: totalCommitted,
      availableForRestOfMonth: availableForRestOfMonth,
      dailySafeLimit: dailySafeLimit,
      daysRemaining: daysRemaining,
      totalDaysInMonth: totalDaysInMonth,
      isPastMonth: isPastMonth,
      isFutureMonth: isFutureMonth,
      isOverBudget: totalCommitted > expectedIncome,
      openInvoices: openInvoices,
    );
  }

  int _calculateDaysRemaining({
    required bool isPastMonth,
    required bool isFutureMonth,
    required bool isCurrentMonth,
    required int totalDaysInMonth,
    required DateTime today,
  }) {
    if (isPastMonth) return 0;
    if (isFutureMonth) return totalDaysInMonth;
    final remaining = totalDaysInMonth - today.day + 1;
    return remaining.clamp(1, totalDaysInMonth);
  }

  Future<double> _nonCardSpentSoFar(DateTime month) async {
    final start = _normalizeMonth(month);
    final end = DateTime(start.year, start.month + 1);

    final rows = await (_db.select(_db.transactions)
          ..where((t) => t.isExpense.equals(true))
          ..where((t) => t.creditCardId.isNull())
          ..where((t) => t.date.isBiggerOrEqualValue(start))
          ..where((t) => t.date.isSmallerThanValue(end)))
        .get();

    return rows.fold<double>(0.0, (sum, t) => sum + t.amount);
  }

  Future<bool> _hasCardInvoicePaymentTransaction(
    String cardId,
    DateTime month,
  ) async {
    final key = 'card_invoice_payment_tx_${cardId}_${month.year}_${month.month}';
    final row = await (_db.select(_db.appSettings)
          ..where((s) => s.key.equals(key)))
        .getSingleOrNull();
    return row != null && row.value.trim().isNotEmpty;
  }

  Future<double> _pendingRecurringExpenses(
    DateTime month, {
    required DateTime today,
    required bool isCurrentMonth,
  }) async {
    final start = _normalizeMonth(month);
    final end = DateTime(start.year, start.month + 1);

    final all = await _recurringRepository.getRecurring();
    var total = 0.0;

    for (final r in all) {
      if (!r.isActive) continue;
      if (r.type != 'expense') continue;
      if (_isRecurringPendingInMonth(
        r,
        start: start,
        end: end,
        today: today,
        isCurrentMonth: isCurrentMonth,
      )) {
        total += r.amount;
      }
    }

    return total;
  }

  bool _isRecurringPendingInMonth(
    RecurringTransaction r, {
    required DateTime start,
    required DateTime end,
    required DateTime today,
    required bool isCurrentMonth,
  }) {
    final next = r.nextDueDate;
    if (next.isBefore(start) || next.isAtSameMomentAs(end) || next.isAfter(end)) {
      return false;
    }
    if (isCurrentMonth) {
      final startOfToday = today;
      return next.isAtSameMomentAs(startOfToday) || next.isAfter(startOfToday);
    }
    return true;
  }

  static DateTime _normalizeMonth(DateTime month) =>
      DateTime(month.year, month.month);

  static double _max(double a, double b) => a > b ? a : b;
}
