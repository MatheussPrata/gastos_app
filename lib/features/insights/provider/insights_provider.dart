import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kuanto_app/features/categories/provider/categories_provider.dart';
import 'package:kuanto_app/features/insights/models/insights_models.dart';
import 'package:kuanto_app/features/insights/services/spending_anomaly_detector.dart';
import 'package:kuanto_app/features/insights/services/subscription_detector.dart';
import 'package:kuanto_app/features/recurring/provider/recurring_provider.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';

const String _dismissalsPrefsKey = 'insights_dismissals_v1';
const String _anomalyPrefix = 'anomaly:';
const String _subscriptionPrefix = 'subscription:';

String _monthKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}';

/// Stable key for dismissing an anomaly for the current month.
String anomalyDismissKey({required String categoryId, DateTime? now}) {
  final reference = now ?? DateTime.now();
  return '$_anomalyPrefix${_monthKey(reference)}:$categoryId';
}

/// Stable key for ignoring a suggested subscription permanently.
String subscriptionDismissKey(String normalizedKey) =>
    '$_subscriptionPrefix$normalizedKey';

/// Persists dismissed insights in SharedPreferences and exposes them as a
/// reactive set so [dashboardInsightsProvider] can hide dismissed items.
class InsightsDismissalNotifier extends StateNotifier<Set<String>> {
  InsightsDismissalNotifier() : super(const <String>{}) {
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(_dismissalsPrefsKey);
      if (!mounted || stored == null) return;
      state = Set<String>.unmodifiable(stored);
    } catch (_) {
      // Dismissals are a convenience; failing to load them must not break
      // the dashboard.
    }
  }

  Future<void> dismissAnomaly(
    SpendingAnomaly anomaly, {
    DateTime? now,
  }) {
    return _add(
      anomalyDismissKey(categoryId: anomaly.categoryId, now: now),
    );
  }

  Future<void> dismissSubscription(ForgottenSubscription subscription) {
    return _add(subscriptionDismissKey(subscription.normalizedKey));
  }

  Future<void> _add(String key) async {
    if (state.contains(key)) return;
    final updated = Set<String>.unmodifiable({...state, key});
    state = updated;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_dismissalsPrefsKey, updated.toList());
    } catch (_) {
      // Keep the in-memory dismissal even if persistence fails.
    }
  }
}

final insightsDismissalsProvider =
    StateNotifierProvider<InsightsDismissalNotifier, Set<String>>(
  (ref) => InsightsDismissalNotifier(),
);

final spendingAnomalyDetectorProvider =
    Provider<SpendingAnomalyDetector>((ref) => const SpendingAnomalyDetector());

final subscriptionDetectorProvider =
    Provider<SubscriptionDetector>((ref) => const SubscriptionDetector());

/// Data source for the dashboard insights card.
///
/// Loads the last five calendar months (the current month plus the previous
/// four), the categories and the active recurring transactions, then runs both
/// pure detectors.
final dashboardInsightsProvider =
    FutureProvider<DashboardInsights>((ref) async {
  final now = DateTime.now();
  final dismissals = ref.watch(insightsDismissalsProvider);

  // Recompute when the reactive lists that feed the card change.
  ref.watch(categoriesListProvider);
  ref.watch(recurringListProvider);

  final transactionsRepository = ref.watch(transactionsRepositoryProvider);
  final categoriesRepository = ref.watch(categoriesRepositoryProvider);
  final recurringRepository = ref.watch(recurringRepositoryProvider);
  final anomalyDetector = ref.watch(spendingAnomalyDetectorProvider);
  final subscriptionDetector = ref.watch(subscriptionDetectorProvider);

  final start = DateTime(now.year, now.month - 4, 1);
  final end = DateTime(now.year, now.month + 1, 1);

  final transactionsFuture = transactionsRepository.getTransactions(
    startDate: start,
    endDate: end,
    limit: 5000,
  );
  final categoriesFuture = categoriesRepository.getCategories();
  final recurringFuture = recurringRepository.getRecurring();

  final transactions = await transactionsFuture;
  final categories = await categoriesFuture;
  final recurring = await recurringFuture;

  final categoriesById = {
    for (final category in categories) category.id: category,
  };
  final activeRecurring =
      recurring.where((item) => item.isActive).toList(growable: false);

  final anomalies = anomalyDetector
      .detect(
        transactions: transactions,
        categoriesById: categoriesById,
        now: now,
      )
      .where(
        (anomaly) => !dismissals.contains(
          anomalyDismissKey(categoryId: anomaly.categoryId, now: now),
        ),
      )
      .toList(growable: false);

  final forgottenSubscriptions = subscriptionDetector
      .detect(
        transactions: transactions,
        activeRecurring: activeRecurring,
        now: now,
      )
      .where(
        (subscription) => !dismissals.contains(
          subscriptionDismissKey(subscription.normalizedKey),
        ),
      )
      .toList(growable: false);

  return DashboardInsights(
    anomalies: List<SpendingAnomaly>.unmodifiable(anomalies),
    forgottenSubscriptions:
        List<ForgottenSubscription>.unmodifiable(forgottenSubscriptions),
  );
});
