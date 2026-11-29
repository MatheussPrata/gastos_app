import 'package:flutter_test/flutter_test.dart';

import 'package:gastos_app/features/categories/models/category_models.dart';
import 'package:gastos_app/features/insights/models/insights_models.dart';
import 'package:gastos_app/features/insights/services/spending_anomaly_detector.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart'
    hide Category;

void main() {
  const detector = SpendingAnomalyDetector();

  group('SpendingAnomalyDetector - projeção após o dia 5', () {
    test('dispara warning entre 20% e 49% e critical a partir de 50%', () {
      final now = DateTime(2026, 11, 10);
      final transactions = <Transaction>[
        ..._baseline('warn', 300, year: 2026),
        ..._baseline('crit', 300, year: 2026),
        _expense(
          id: 'warn-current',
          amount: 130,
          date: DateTime(2026, 11, 5),
          categoryId: 'warn',
        ),
        _expense(
          id: 'crit-current',
          amount: 200,
          date: DateTime(2026, 11, 6),
          categoryId: 'crit',
        ),
      ];

      final anomalies = detector.detect(
        transactions: transactions,
        categoriesById: _categories(['warn', 'crit']),
        now: now,
      );

      expect(anomalies, hasLength(2));
      expect(anomalies.map((a) => a.categoryId), ['crit', 'warn']);

      final warn = anomalies.firstWhere((a) => a.categoryId == 'warn');
      expect(warn.baselineAverage, closeTo(300, 0.001));
      expect(warn.projectedSpend, closeTo(390, 0.001));
      expect(warn.percentAboveBaseline, closeTo(30, 0.001));
      expect(warn.excessAmount, closeTo(90, 0.001));
      expect(warn.severity, AnomalySeverity.warning);

      final crit = anomalies.firstWhere((a) => a.categoryId == 'crit');
      expect(crit.projectedSpend, closeTo(600, 0.001));
      expect(crit.percentAboveBaseline, closeTo(100, 0.001));
      expect(crit.excessAmount, closeTo(300, 0.001));
      expect(crit.severity, AnomalySeverity.critical);
    });
  });

  group('SpendingAnomalyDetector - antes do dia 5', () {
    test('só dispara se gasto real superou baseline*1.20 e excesso >= 50', () {
      final now = DateTime(2026, 11, 3);
      final transactions = <Transaction>[
        ..._baseline('fires', 100, year: 2026),
        ..._baseline('low-excess', 100, year: 2026),
        ..._baseline('under-threshold', 100, year: 2026),
        _expense(
          id: 'fires-current',
          amount: 200,
          date: DateTime(2026, 11, 2),
          categoryId: 'fires',
        ),
        _expense(
          id: 'low-excess-current',
          amount: 140,
          date: DateTime(2026, 11, 2),
          categoryId: 'low-excess',
        ),
        _expense(
          id: 'under-threshold-current',
          amount: 110,
          date: DateTime(2026, 11, 2),
          categoryId: 'under-threshold',
        ),
      ];

      final anomalies = detector.detect(
        transactions: transactions,
        categoriesById: _categories(['fires', 'low-excess', 'under-threshold']),
        now: now,
      );

      expect(anomalies, hasLength(1));
      expect(anomalies.single.categoryId, 'fires');
      expect(anomalies.single.projectedSpend, closeTo(200, 0.001));
      expect(anomalies.single.percentAboveBaseline, closeTo(100, 0.001));
      expect(anomalies.single.severity, AnomalySeverity.critical);
    });
  });

  group('SpendingAnomalyDetector - filtros', () {
    test('ignora baseline menor que 30 e excesso menor que 50', () {
      final now = DateTime(2026, 11, 10);
      final transactions = <Transaction>[
        ..._baseline('low-baseline', 20, year: 2026),
        ..._baseline('small-excess', 40, year: 2026),
        _expense(
          id: 'low-baseline-current',
          amount: 1000,
          date: DateTime(2026, 11, 3),
          categoryId: 'low-baseline',
        ),
        _expense(
          id: 'small-excess-current',
          amount: 17,
          date: DateTime(2026, 11, 3),
          categoryId: 'small-excess',
        ),
      ];

      final anomalies = detector.detect(
        transactions: transactions,
        categoriesById: _categories(['low-baseline', 'small-excess']),
        now: now,
      );

      expect(anomalies, isEmpty);
    });

    test('ordena por percentual decrescente e limita a quatro alertas', () {
      final now = DateTime(2026, 11, 10);
      final spends = {
        'c1': 50.0,
        'c2': 55.0,
        'c3': 60.0,
        'c4': 65.0,
        'c5': 70.0,
      };
      final transactions = <Transaction>[
        for (final id in spends.keys) ..._baseline(id, 100, year: 2026),
        for (final entry in spends.entries)
          _expense(
            id: '${entry.key}-current',
            amount: entry.value,
            date: DateTime(2026, 11, 5),
            categoryId: entry.key,
          ),
      ];

      final anomalies = detector.detect(
        transactions: transactions,
        categoriesById: _categories(spends.keys.toList()),
        now: now,
      );

      expect(anomalies, hasLength(4));
      expect(
        anomalies.map((a) => a.categoryId).toList(),
        ['c5', 'c4', 'c3', 'c2'],
      );
      for (var i = 1; i < anomalies.length; i++) {
        expect(
          anomalies[i - 1].percentAboveBaseline,
          greaterThanOrEqualTo(anomalies[i].percentAboveBaseline),
        );
      }
    });
  });
}

List<Transaction> _baseline(
  String categoryId,
  double amount, {
  required int year,
}) {
  return [
    for (final month in [8, 9, 10])
      _expense(
        id: 'base-$categoryId-$year-$month',
        amount: amount,
        date: DateTime(year, month, 10),
        categoryId: categoryId,
      ),
  ];
}

Transaction _expense({
  required String id,
  required double amount,
  required DateTime date,
  required String categoryId,
}) {
  return Transaction(
    id: id,
    userId: 'user-1',
    amount: amount,
    description: 'tx-$id',
    date: date,
    categoryId: categoryId,
    createdAt: date,
    updatedAt: date,
  );
}

Map<String, Category> _categories(List<String> ids) {
  return {
    for (final id in ids)
      id: Category(
        id: id,
        name: 'Categoria $id',
        color: 0xFF2D9CDB,
        icon: 'category',
      ),
  };
}
