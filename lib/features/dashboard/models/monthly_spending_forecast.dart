import 'package:flutter/foundation.dart';

/// Summary of a single open invoice for the monthly spending forecast.
@immutable
class OpenInvoiceSummary {
  const OpenInvoiceSummary({
    required this.cardId,
    required this.cardName,
    required this.amount,
  });

  final String cardId;
  final String cardName;
  final double amount;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OpenInvoiceSummary &&
          runtimeType == other.runtimeType &&
          cardId == other.cardId &&
          cardName == other.cardName &&
          amount == other.amount;

  @override
  int get hashCode => Object.hash(cardId, cardName, amount);

  @override
  String toString() =>
      'OpenInvoiceSummary(cardId: $cardId, cardName: $cardName, amount: $amount)';
}

/// Forecast of how much can still be safely spent per day until the end of
/// the month, considering income, committed expenses, invoices and reserves.
@immutable
class MonthSpendingForecast {
  const MonthSpendingForecast({
    required this.month,
    required this.expectedIncome,
    required this.actualIncomeSoFar,
    required this.nonCardSpentSoFar,
    required this.openInvoicesTotal,
    required this.paidInvoicesTotal,
    required this.pendingRecurringExpenses,
    required this.reserveAmount,
    required this.totalCommitted,
    required this.availableForRestOfMonth,
    required this.dailySafeLimit,
    required this.daysRemaining,
    required this.totalDaysInMonth,
    required this.isPastMonth,
    required this.isFutureMonth,
    required this.isOverBudget,
    required this.openInvoices,
  });

  /// Reference month (normalized to the first day).
  final DateTime month;

  /// Income considered for the forecast (manual plan value or actual income).
  final double expectedIncome;

  /// Real income transactions received so far in the month.
  final double actualIncomeSoFar;

  /// Expenses already paid outside credit cards in the month.
  final double nonCardSpentSoFar;

  /// Sum of open (unpaid) credit card invoice totals.
  final double openInvoicesTotal;

  /// Sum of paid credit card invoice totals that are not double-counted by a
  /// payment transaction.
  final double paidInvoicesTotal;

  /// Active recurring expenses still pending in the month.
  final double pendingRecurringExpenses;

  /// Reserve amount configured in the budget plan.
  final double reserveAmount;

  /// Everything already committed: non-card spent + open invoices + paid
  /// invoices + pending recurrences + reserve.
  final double totalCommitted;

  /// Income left after all committed amounts.
  final double availableForRestOfMonth;

  /// Safe daily spending limit for the remaining days.
  final double dailySafeLimit;

  /// Days left in the month (including today when in the current month).
  final int daysRemaining;

  /// Total number of days in the reference month.
  final int totalDaysInMonth;

  /// Whether the reference month is before the current month.
  final bool isPastMonth;

  /// Whether the reference month is after the current month.
  final bool isFutureMonth;

  /// Whether the committed amount exceeds expected income.
  final bool isOverBudget;

  /// Per-card breakdown of open invoices.
  final List<OpenInvoiceSummary> openInvoices;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthSpendingForecast &&
          runtimeType == other.runtimeType &&
          month == other.month &&
          expectedIncome == other.expectedIncome &&
          actualIncomeSoFar == other.actualIncomeSoFar &&
          nonCardSpentSoFar == other.nonCardSpentSoFar &&
          openInvoicesTotal == other.openInvoicesTotal &&
          paidInvoicesTotal == other.paidInvoicesTotal &&
          pendingRecurringExpenses == other.pendingRecurringExpenses &&
          reserveAmount == other.reserveAmount &&
          totalCommitted == other.totalCommitted &&
          availableForRestOfMonth == other.availableForRestOfMonth &&
          dailySafeLimit == other.dailySafeLimit &&
          daysRemaining == other.daysRemaining &&
          totalDaysInMonth == other.totalDaysInMonth &&
          isPastMonth == other.isPastMonth &&
          isFutureMonth == other.isFutureMonth &&
          isOverBudget == other.isOverBudget &&
          listEquals(openInvoices, other.openInvoices);

  @override
  int get hashCode => Object.hash(
        month,
        expectedIncome,
        actualIncomeSoFar,
        nonCardSpentSoFar,
        openInvoicesTotal,
        paidInvoicesTotal,
        pendingRecurringExpenses,
        reserveAmount,
        totalCommitted,
        availableForRestOfMonth,
        dailySafeLimit,
        daysRemaining,
        totalDaysInMonth,
        isPastMonth,
        isFutureMonth,
        isOverBudget,
        Object.hashAll(openInvoices),
      );

  @override
  String toString() =>
      'MonthSpendingForecast(month: $month, expectedIncome: $expectedIncome, '
      'dailySafeLimit: $dailySafeLimit, daysRemaining: $daysRemaining, '
      'availableForRestOfMonth: $availableForRestOfMonth)';
}
