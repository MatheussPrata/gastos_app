import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kuanto_app/core/database/app_database.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/dashboard/models/monthly_spending_forecast.dart';
import 'package:kuanto_app/features/dashboard/services/monthly_spending_forecast_service.dart';
import 'package:kuanto_app/features/planning/provider/planning_provider.dart';
import 'package:kuanto_app/features/recurring/provider/recurring_provider.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';

/// Service provider so tests can override it easily.
final monthlySpendingForecastServiceProvider =
    Provider<MonthlySpendingForecastService>((ref) {
  return MonthlySpendingForecastService(database: AppDatabase());
});

/// Reactive forecast for the currently selected month.
///
/// Watches the providers that influence the forecast so the UI updates
/// automatically when transactions, planning, cards or recurring items change.
final monthlySpendingForecastProvider =
    FutureProvider<MonthSpendingForecast>((ref) async {
  final month = ref.watch(selectedMonthProvider);

  // These watches ensure the provider rebuilds when the underlying data
  // changes, even though the service recomputes everything from the database.
  ref.watch(monthTransactionsProvider);
  ref.watch(monthPlanningProvider);
  ref.watch(cardsWithSpentProvider(month));
  ref.watch(recurringListProvider);

  final service = ref.watch(monthlySpendingForecastServiceProvider);
  return service.calculate(month);
});
