import 'package:flutter/foundation.dart';

enum AnomalySeverity { warning, critical }

@immutable
class SpendingAnomaly {
  const SpendingAnomaly({
    required this.categoryId,
    required this.categoryName,
    required this.categoryColor,
    required this.currentSpend,
    required this.baselineAverage,
    required this.projectedSpend,
    required this.percentAboveBaseline,
    required this.excessAmount,
    required this.severity,
  });

  final String categoryId;
  final String categoryName;
  final int categoryColor;
  final double currentSpend;
  final double baselineAverage;
  final double projectedSpend;
  final double percentAboveBaseline;
  final double excessAmount;
  final AnomalySeverity severity;
}

@immutable
class ForgottenSubscription {
  const ForgottenSubscription({
    required this.normalizedKey,
    required this.suggestedName,
    required this.averageAmount,
    required this.estimatedDayOfMonth,
    required this.occurrences,
    required this.lastChargeDate,
    this.categoryId,
    this.creditCardId,
  });

  final String normalizedKey;
  final String suggestedName;
  final double averageAmount;
  final int estimatedDayOfMonth;
  final int occurrences;
  final DateTime lastChargeDate;
  final String? categoryId;
  final String? creditCardId;
}

@immutable
class DashboardInsights {
  const DashboardInsights({
    required this.anomalies,
    required this.forgottenSubscriptions,
  });

  const DashboardInsights.empty()
      : anomalies = const <SpendingAnomaly>[],
        forgottenSubscriptions = const <ForgottenSubscription>[];

  final List<SpendingAnomaly> anomalies;
  final List<ForgottenSubscription> forgottenSubscriptions;

  bool get isEmpty => anomalies.isEmpty && forgottenSubscriptions.isEmpty;
}
