import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kuanto_app/features/categories/provider/categories_provider.dart';
import 'package:kuanto_app/features/goals/provider/goals_provider.dart';
import 'package:kuanto_app/features/insights/models/monthly_wrapped.dart';
import 'package:kuanto_app/features/insights/services/monthly_wrapped_service.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';

const String _seenPrefix = 'wrapped_seen_';

String monthlyWrappedMonthKey(DateTime month) =>
    '${month.year}-${month.month.toString().padLeft(2, '0')}';

String monthlyWrappedSeenKey(DateTime month) =>
    '$_seenPrefix${monthlyWrappedMonthKey(month)}';

/// Último mês fechado (o mês anterior ao atual).
DateTime previousClosedMonth([DateTime? now]) {
  final reference = now ?? DateTime.now();
  return DateTime(reference.year, reference.month - 1, 1);
}

/// Service provider so tests can override the database dependencies.
final monthlyWrappedServiceProvider = Provider<MonthlyWrappedService>((ref) {
  return MonthlyWrappedService();
});

/// Fechamento do mês encerrado. `null` significa o mês anterior ao atual.
final monthlyWrappedProvider =
    FutureProvider.family<MonthlyWrapped, DateTime?>((ref, closedMonth) async {
  // Recalcula quando as transações, categorias ou metas mudam.
  ref.watch(monthTransactionsProvider);
  ref.watch(monthlyStatsProvider);
  ref.watch(categoriesListProvider);
  ref.watch(goalsProvider);

  final service = ref.watch(monthlyWrappedServiceProvider);
  return service.loadOrCompute(closedMonth);
});

/// Mantém em memória os meses cujo fechamento já foi visto pelo usuário.
///
/// Cada mês é persistido no SharedPreferences na chave
/// `wrapped_seen_YYYY-MM`.
class MonthlyWrappedSeenNotifier
    extends StateNotifier<AsyncValue<Set<String>>> {
  MonthlyWrappedSeenNotifier() : super(const AsyncValue.loading()) {
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = {
        for (final key in prefs.getKeys())
          if (key.startsWith(_seenPrefix) && (prefs.getBool(key) ?? false))
            key.substring(_seenPrefix.length),
      };
      if (!mounted) return;
      state = AsyncValue.data(seen);
    } catch (_) {
      if (!mounted) return;
      state = const AsyncValue.data(<String>{});
    }
  }

  bool isSeen(DateTime month) {
    final seen = state.valueOrNull;
    if (seen == null) return false;
    return seen.contains(monthlyWrappedMonthKey(month));
  }

  Future<void> markSeen(DateTime month) async {
    final key = monthlyWrappedMonthKey(month);
    final seen = state.valueOrNull ?? const <String>{};
    if (!seen.contains(key)) {
      state = AsyncValue.data({...seen, key});
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(monthlyWrappedSeenKey(month), true);
    } catch (_) {
      // A marcação em memória já basta para esconder o banner nesta sessão.
    }
  }
}

final monthlyWrappedSeenProvider =
    StateNotifierProvider<MonthlyWrappedSeenNotifier, AsyncValue<Set<String>>>(
  (ref) => MonthlyWrappedSeenNotifier(),
);
