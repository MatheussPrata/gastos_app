import 'package:flutter/foundation.dart';

/// Crescimento de gastos de uma categoria no mês fechado comparado ao anterior.
@immutable
class WrappedCategoryGrowth {
  const WrappedCategoryGrowth({
    required this.categoryId,
    required this.categoryName,
    required this.categoryColor,
    required this.currentAmount,
    required this.previousAmount,
    required this.deltaAmount,
    this.percentChange,
  });

  factory WrappedCategoryGrowth.fromJson(Map<String, dynamic> json) {
    return WrappedCategoryGrowth(
      categoryId: _asString(json['categoryId']),
      categoryName: _asString(json['categoryName']),
      categoryColor: _asInt(json['categoryColor']),
      currentAmount: _asDouble(json['currentAmount']),
      previousAmount: _asDouble(json['previousAmount']),
      deltaAmount: _asDouble(json['deltaAmount']),
      percentChange: _asNullableDouble(json['percentChange']),
    );
  }

  final String categoryId;
  final String categoryName;
  final int categoryColor;
  final double currentAmount;
  final double previousAmount;
  final double deltaAmount;
  final double? percentChange;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'categoryId': categoryId,
        'categoryName': categoryName,
        'categoryColor': categoryColor,
        'currentAmount': currentAmount,
        'previousAmount': previousAmount,
        'deltaAmount': deltaAmount,
        'percentChange': percentChange,
      };
}

/// Maior gasto único do mês fechado.
@immutable
class WrappedHighlightTransaction {
  const WrappedHighlightTransaction({
    required this.id,
    required this.description,
    required this.amount,
    required this.date,
    required this.categoryName,
  });

  factory WrappedHighlightTransaction.fromJson(Map<String, dynamic> json) {
    return WrappedHighlightTransaction(
      id: _asString(json['id']),
      description: _asString(json['description']),
      amount: _asDouble(json['amount']),
      date: _asDate(json['date']),
      categoryName: _asString(json['categoryName']),
    );
  }

  final String id;
  final String description;
  final double amount;
  final DateTime date;
  final String categoryName;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'description': description,
        'amount': amount,
        'date': date.toIso8601String(),
        'categoryName': categoryName,
      };
}

/// Progresso de uma meta no fechamento do mês.
@immutable
class WrappedGoalProgress {
  const WrappedGoalProgress({
    required this.goalId,
    required this.name,
    required this.targetAmount,
    required this.savedAmount,
    required this.percentComplete,
    this.deltaFromPreviousMonth,
  });

  factory WrappedGoalProgress.fromJson(Map<String, dynamic> json) {
    return WrappedGoalProgress(
      goalId: _asString(json['goalId']),
      name: _asString(json['name']),
      targetAmount: _asDouble(json['targetAmount']),
      savedAmount: _asDouble(json['savedAmount']),
      percentComplete: _asDouble(json['percentComplete']),
      deltaFromPreviousMonth: _asNullableDouble(
        json['deltaFromPreviousMonth'],
      ),
    );
  }

  final String goalId;
  final String name;
  final double targetAmount;
  final double savedAmount;
  final double percentComplete;
  final double? deltaFromPreviousMonth;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'goalId': goalId,
        'name': name,
        'targetAmount': targetAmount,
        'savedAmount': savedAmount,
        'percentComplete': percentComplete,
        'deltaFromPreviousMonth': deltaFromPreviousMonth,
      };
}

/// Ponto do histórico de saldo usado no gráfico do fechamento.
@immutable
class WrappedBalancePoint {
  const WrappedBalancePoint({
    required this.monthKey,
    required this.label,
    required this.income,
    required this.expense,
    required this.balance,
  });

  factory WrappedBalancePoint.fromJson(Map<String, dynamic> json) {
    return WrappedBalancePoint(
      monthKey: _asString(json['monthKey']),
      label: _asString(json['label']),
      income: _asDouble(json['income']),
      expense: _asDouble(json['expense']),
      balance: _asDouble(json['balance']),
    );
  }

  final String monthKey;
  final String label;
  final double income;
  final double expense;
  final double balance;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'monthKey': monthKey,
        'label': label,
        'income': income,
        'expense': expense,
        'balance': balance,
      };
}

/// Resumo completo do fechamento mensal no estilo "Wrapped".
@immutable
class MonthlyWrapped {
  const MonthlyWrapped({
    required this.closedMonth,
    required this.previousMonth,
    required this.income,
    required this.expense,
    required this.savings,
    required this.previousIncome,
    required this.previousExpense,
    required this.previousSavings,
    required this.savingsDelta,
    required this.savingsRate,
    required this.goalsProgress,
    required this.balanceHistory,
    required this.transactionCount,
    required this.hasData,
    this.expenseChangePercent,
    this.topGrowingCategory,
    this.biggestExpense,
  });

  factory MonthlyWrapped.fromJson(Map<String, dynamic> json) {
    return MonthlyWrapped(
      closedMonth: _asDate(json['closedMonth']),
      previousMonth: _asDate(json['previousMonth']),
      income: _asDouble(json['income']),
      expense: _asDouble(json['expense']),
      savings: _asDouble(json['savings']),
      previousIncome: _asDouble(json['previousIncome']),
      previousExpense: _asDouble(json['previousExpense']),
      previousSavings: _asDouble(json['previousSavings']),
      savingsDelta: _asDouble(json['savingsDelta']),
      savingsRate: _asDouble(json['savingsRate']),
      expenseChangePercent: _asNullableDouble(json['expenseChangePercent']),
      topGrowingCategory: _asMap(json['topGrowingCategory']) == null
          ? null
          : WrappedCategoryGrowth.fromJson(
              _asMap(json['topGrowingCategory'])!,
            ),
      biggestExpense: _asMap(json['biggestExpense']) == null
          ? null
          : WrappedHighlightTransaction.fromJson(
              _asMap(json['biggestExpense'])!,
            ),
      goalsProgress: _asList(json['goalsProgress'])
          .map(WrappedGoalProgress.fromJson)
          .toList(growable: false),
      balanceHistory: _asList(json['balanceHistory'])
          .map(WrappedBalancePoint.fromJson)
          .toList(growable: false),
      transactionCount: _asInt(json['transactionCount']),
      hasData: json['hasData'] as bool? ?? false,
    );
  }

  final DateTime closedMonth;
  final DateTime previousMonth;
  final double income;
  final double expense;
  final double savings;
  final double previousIncome;
  final double previousExpense;
  final double previousSavings;
  final double savingsDelta;
  final double savingsRate;
  final double? expenseChangePercent;
  final WrappedCategoryGrowth? topGrowingCategory;
  final WrappedHighlightTransaction? biggestExpense;
  final List<WrappedGoalProgress> goalsProgress;
  final List<WrappedBalancePoint> balanceHistory;
  final int transactionCount;
  final bool hasData;

  bool get hasHighlights =>
      topGrowingCategory != null || biggestExpense != null;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'closedMonth': closedMonth.toIso8601String(),
        'previousMonth': previousMonth.toIso8601String(),
        'income': income,
        'expense': expense,
        'savings': savings,
        'previousIncome': previousIncome,
        'previousExpense': previousExpense,
        'previousSavings': previousSavings,
        'savingsDelta': savingsDelta,
        'savingsRate': savingsRate,
        'expenseChangePercent': expenseChangePercent,
        'topGrowingCategory': topGrowingCategory?.toJson(),
        'biggestExpense': biggestExpense?.toJson(),
        'goalsProgress': [
          for (final goal in goalsProgress) goal.toJson(),
        ],
        'balanceHistory': [
          for (final point in balanceHistory) point.toJson(),
        ],
        'transactionCount': transactionCount,
        'hasData': hasData,
      };
}

String _asString(Object? value) => value?.toString() ?? '';

double _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

double? _asNullableDouble(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

int _asInt(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

DateTime _asDate(Object? value) {
  final parsed = DateTime.tryParse(value?.toString() ?? '');
  return parsed ?? DateTime.fromMillisecondsSinceEpoch(0);
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is! Map) return null;
  return Map<String, dynamic>.from(value);
}

List<Map<String, dynamic>> _asList(Object? value) {
  if (value is! List) return const <Map<String, dynamic>>[];
  return [
    for (final item in value)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}
