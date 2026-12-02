import 'package:kuanto_app/features/categories/models/category_models.dart';
import 'package:kuanto_app/features/insights/models/insights_models.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart'
    hide Category, RecurringTransaction;

/// Detects categories whose current month spending is projected to end well
/// above the average of the previous three complete months.
class SpendingAnomalyDetector {
  const SpendingAnomalyDetector();

  static const double _minBaseline = 30;
  static const double _alertRatio = 1.20;
  static const double _minExcess = 50;
  static const int _maxAlerts = 4;

  List<SpendingAnomaly> detect({
    required List<Transaction> transactions,
    required Map<String, Category> categoriesById,
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    final currentStart = DateTime(reference.year, reference.month, 1);
    final currentEnd = DateTime(reference.year, reference.month + 1, 1);
    final baselineStart = DateTime(reference.year, reference.month - 3, 1);
    final daysInMonth = DateTime(reference.year, reference.month + 1, 0).day;
    final day = reference.day;

    final currentSpend = <String, double>{};
    final baselineTotals = <String, double>{};

    for (final transaction in transactions) {
      if (!transaction.isExpense) continue;
      final categoryId = transaction.categoryId;
      if (categoryId == null || categoryId.isEmpty) continue;

      final date = transaction.date;
      if (!date.isBefore(currentStart) && date.isBefore(currentEnd)) {
        currentSpend[categoryId] =
            (currentSpend[categoryId] ?? 0) + transaction.amount;
      } else if (!date.isBefore(baselineStart) && date.isBefore(currentStart)) {
        baselineTotals[categoryId] =
            (baselineTotals[categoryId] ?? 0) + transaction.amount;
      }
    }

    final anomalies = <SpendingAnomaly>[];

    for (final entry in currentSpend.entries) {
      final categoryId = entry.key;
      final spent = entry.value;
      if (spent <= 0) continue;

      final baselineAverage = (baselineTotals[categoryId] ?? 0) / 3.0;
      if (baselineAverage < _minBaseline) continue;

      // Before day 5 there is not enough of the month to extrapolate safely.
      final projected = day >= 5 ? spent * (daysInMonth / day) : spent;
      if (projected <= baselineAverage * _alertRatio) continue;

      final excess = projected - baselineAverage;
      if (excess < _minExcess) continue;

      final category = categoriesById[categoryId];
      if (category == null) continue;

      final percentAbove = (excess / baselineAverage) * 100;
      anomalies.add(
        SpendingAnomaly(
          categoryId: categoryId,
          categoryName: category.name,
          categoryColor: category.color,
          currentSpend: spent,
          baselineAverage: baselineAverage,
          projectedSpend: projected,
          percentAboveBaseline: percentAbove,
          excessAmount: excess,
          severity: percentAbove >= 50
              ? AnomalySeverity.critical
              : AnomalySeverity.warning,
        ),
      );
    }

    anomalies.sort((a, b) {
      final byPercent =
          b.percentAboveBaseline.compareTo(a.percentAboveBaseline);
      if (byPercent != 0) return byPercent;
      return b.excessAmount.compareTo(a.excessAmount);
    });

    return anomalies.take(_maxAlerts).toList(growable: false);
  }
}
