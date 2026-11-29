import 'package:gastos_app/features/insights/models/insights_models.dart';
import 'package:gastos_app/features/recurring/models/recurring_models.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart'
    hide Category, RecurringTransaction;

/// Finds recurring-looking charges that are not registered as recurring
/// transactions yet (forgotten subscriptions).
class SubscriptionDetector {
  const SubscriptionDetector();

  static const int _minDistinctMonths = 3;
  static const double _consistencyRatio = 0.15;
  static const double _consistencyAbsolute = 5;
  static const int _maxSuggestions = 5;

  static const Map<String, String> _accents = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
  };

  static const Set<String> _monthNames = {
    'janeiro',
    'fevereiro',
    'marco',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
    'jan',
    'fev',
    'mar',
    'abr',
    'mai',
    'jun',
    'jul',
    'ago',
    'set',
    'out',
    'nov',
    'dez',
  };

  static final RegExp _nonAlphanumeric = RegExp('[^a-z0-9]+');
  static final RegExp _digitsOnly = RegExp(r'^\d+$');

  List<ForgottenSubscription> detect({
    required List<Transaction> transactions,
    required List<RecurringTransaction> activeRecurring,
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    final windowStart = DateTime(reference.year, reference.month - 4, 1);
    final windowEnd = DateTime(reference.year, reference.month + 1, 1);

    final groups = <String, List<Transaction>>{};

    for (final transaction in transactions) {
      if (!transaction.isExpense || transaction.isInstallment) continue;
      if (transaction.amount <= 0) continue;
      if (transaction.date.isBefore(windowStart)) continue;
      if (!transaction.date.isBefore(windowEnd)) continue;

      final key = normalizeDescription(transaction.description);
      if (key.length < 3) continue;
      groups.putIfAbsent(key, () => <Transaction>[]).add(transaction);
    }

    final active = activeRecurring.where((item) => item.isActive).toList();
    final result = <ForgottenSubscription>[];

    for (final entry in groups.entries) {
      final normalizedKey = entry.key;
      final charges = entry.value..sort((a, b) => a.date.compareTo(b.date));

      final distinctMonths = charges.map(_monthKey).toSet();
      if (distinctMonths.length < _minDistinctMonths) continue;

      final average = _averageAmount(charges);
      if (average <= 0) continue;

      final maxDeviation = charges
          .map((charge) => (charge.amount - average).abs())
          .reduce((a, b) => a > b ? a : b);
      final consistent = maxDeviation <= average * _consistencyRatio ||
          maxDeviation <= _consistencyAbsolute;
      if (!consistent) continue;

      final categoryId = _mostFrequent(
        charges.map((charge) => charge.categoryId),
      );
      final creditCardId = _mostFrequent(
        charges.map((charge) => charge.creditCardId),
      );

      if (_matchesActiveRecurring(
        normalizedKey: normalizedKey,
        categoryId: categoryId,
        averageAmount: average,
        activeRecurring: active,
      )) {
        continue;
      }

      final lastChargeDate = charges.last.date;
      result.add(
        ForgottenSubscription(
          normalizedKey: normalizedKey,
          suggestedName: _suggestedName(charges),
          averageAmount: average,
          estimatedDayOfMonth: _medianDay(charges),
          occurrences: distinctMonths.length,
          lastChargeDate: lastChargeDate,
          categoryId: categoryId,
          creditCardId: creditCardId,
        ),
      );
    }

    result.sort((a, b) => b.averageAmount.compareTo(a.averageAmount));
    return result.take(_maxSuggestions).toList(growable: false);
  }

  /// Lowercase, accent-insensitive, punctuation/digit-free description key.
  static String normalizeDescription(String input) {
    var value = input.toLowerCase();
    for (final entry in _accents.entries) {
      value = value.replaceAll(entry.key, entry.value);
    }

    final tokens = value
        .replaceAll(_nonAlphanumeric, ' ')
        .split(' ')
        .where((token) => token.isNotEmpty)
        .where((token) => !_digitsOnly.hasMatch(token))
        .where((token) => !_monthNames.contains(token));

    return tokens.join(' ').trim();
  }

  bool _matchesActiveRecurring({
    required String normalizedKey,
    required String? categoryId,
    required double averageAmount,
    required List<RecurringTransaction> activeRecurring,
  }) {
    for (final recurring in activeRecurring) {
      final recurringKey = normalizeDescription(recurring.description);
      if (recurringKey.isNotEmpty && recurringKey == normalizedKey) {
        return true;
      }

      final sameCategory = categoryId != null &&
          categoryId.isNotEmpty &&
          recurring.categoryId == categoryId;
      if (sameCategory) {
        final difference = (averageAmount - recurring.amount).abs();
        if (difference <= averageAmount * 0.10) return true;
      }
    }
    return false;
  }

  static double _averageAmount(List<Transaction> charges) {
    if (charges.isEmpty) return 0;
    final total = charges.fold<double>(
      0,
      (sum, charge) => sum + charge.amount,
    );
    return total / charges.length;
  }

  static int _medianDay(List<Transaction> charges) {
    final days = charges.map((charge) => charge.date.day).toList()..sort();
    if (days.isEmpty) return DateTime.now().day;
    final middle = days.length ~/ 2;
    final day = days.length.isOdd
        ? days[middle]
        : ((days[middle - 1] + days[middle]) / 2).round();
    return day.clamp(1, 31).toInt();
  }

  static String _monthKey(Transaction transaction) {
    final date = transaction.date;
    return '${date.year}-${date.month.toString().padLeft(2, '0')}';
  }

  static String? _mostFrequent(Iterable<String?> values) {
    final counts = <String, int>{};
    for (final value in values) {
      if (value == null || value.isEmpty) continue;
      counts[value] = (counts[value] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  static String _suggestedName(List<Transaction> charges) {
    final counts = <String, int>{};
    final firstSeen = <String, String>{};
    for (final charge in charges) {
      final key = normalizeDescription(charge.description);
      if (key.isEmpty) continue;
      counts[key] = (counts[key] ?? 0) + 1;
      firstSeen.putIfAbsent(key, () => charge.description.trim());
    }
    if (counts.isEmpty) return charges.last.description.trim();

    final best = counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    final name = firstSeen[best] ?? best;
    return name.isEmpty ? best : name;
  }
}
