import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart' as db;
import '../models/receipt_price_analytics.dart';
import '../services/receipt_price_analytics_service.dart';

/// Períodos disponíveis para análise de histórico de preços.
enum PriceHistoryPeriod {
  /// Últimos 3 meses.
  threeMonths,

  /// Últimos 6 meses.
  sixMonths,

  /// Últimos 12 meses.
  twelveMonths,

  /// Todo o histórico disponível.
  all,
}

/// Provider do período selecionado na tela de histórico de preços.
final priceHistoryPeriodProvider = StateProvider<PriceHistoryPeriod>(
  (_) => PriceHistoryPeriod.threeMonths,
);

/// Provider do serviço de análise de preços.
final receiptPriceAnalyticsServiceProvider = Provider<ReceiptPriceAnalyticsService>(
  (_) => ReceiptPriceAnalyticsService(database: db.AppDatabase()),
);

/// Provider que expõe a análise de preços de acordo com o período selecionado.
final receiptPriceAnalyticsProvider = FutureProvider<ReceiptPriceAnalytics>((ref) {
  final period = ref.watch(priceHistoryPeriodProvider);
  final service = ref.watch(receiptPriceAnalyticsServiceProvider);

  final since = _sinceFor(period);
  return service.buildAnalytics(since: since);
});

DateTime? _sinceFor(PriceHistoryPeriod period) {
  final now = DateTime.now();
  switch (period) {
    case PriceHistoryPeriod.threeMonths:
      return DateTime(now.year, now.month - 3, now.day);
    case PriceHistoryPeriod.sixMonths:
      return DateTime(now.year, now.month - 6, now.day);
    case PriceHistoryPeriod.twelveMonths:
      return DateTime(now.year - 1, now.month, now.day);
    case PriceHistoryPeriod.all:
      return null;
  }
}
