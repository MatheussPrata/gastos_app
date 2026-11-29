import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import 'package:gastos_app/core/database/app_database.dart'
    show AppDatabase, AppSettingsCompanion, Goal;
import 'package:gastos_app/features/categories/models/category_models.dart';
import 'package:gastos_app/features/categories/repository/categories_repository.dart';
import 'package:gastos_app/features/goals/repository/goals_repository.dart';
import 'package:gastos_app/features/insights/models/monthly_wrapped.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart'
    show MonthlyStats, Transaction;
import 'package:gastos_app/features/transactions/repository/transactions_repository.dart';

const List<String> _shortMonthNames = [
  'Jan',
  'Fev',
  'Mar',
  'Abr',
  'Mai',
  'Jun',
  'Jul',
  'Ago',
  'Set',
  'Out',
  'Nov',
  'Dez',
];

const String _uncategorizedKey = '__uncategorized__';
const String _snapshotPrefix = 'wrapped_snapshot_';

/// Monta o fechamento mensal ("Wrapped") do mês encerrado.
///
/// [buildWrapped] é puro e determinístico para facilitar os testes. Já
/// [loadOrCompute] busca os dados locais e persiste um snapshot leve das metas
/// em `AppSettings`, sem criar tabelas novas.
class MonthlyWrappedService {
  MonthlyWrappedService({
    AppDatabase? database,
    TransactionsRepository? transactionsRepository,
    CategoriesRepository? categoriesRepository,
    GoalsRepository? goalsRepository,
  })  : _db = database ?? AppDatabase(),
        _transactionsRepository = transactionsRepository ??
            TransactionsRepository(database: database),
        _categoriesRepository =
            categoriesRepository ?? CategoriesRepository(database: database),
        _goalsRepository =
            goalsRepository ?? GoalsRepository(database: database);

  final AppDatabase _db;
  final TransactionsRepository _transactionsRepository;
  final CategoriesRepository _categoriesRepository;
  final GoalsRepository _goalsRepository;

  /// Calcula o resumo do mês encerrado a partir de dados já carregados.
  MonthlyWrapped buildWrapped({
    required DateTime closedMonth,
    required List<Transaction> transactions,
    required Map<String, Category> categoriesById,
    required List<Goal> goals,
    Map<String, double>? previousGoalSavedMap,
    required List<MonthlyStats> last6MonthsStats,
  }) {
    final closed = _normalizeMonth(closedMonth);
    final previous = DateTime(closed.year, closed.month - 1, 1);
    final closedTransactions = _transactionsInMonth(transactions, closed);
    final previousTransactions = _transactionsInMonth(transactions, previous);

    final totals = _totalsFor(closedTransactions);
    final previousTotals = _totalsFor(previousTransactions);
    final savings = totals.income - totals.expense;
    final previousSavings = previousTotals.income - previousTotals.expense;
    final savingsRate = totals.income > 0 ? savings / totals.income : 0.0;
    final expenseChangePercent = previousTotals.expense > 0
        ? ((totals.expense - previousTotals.expense) / previousTotals.expense) *
            100
        : null;

    return MonthlyWrapped(
      closedMonth: closed,
      previousMonth: previous,
      income: totals.income,
      expense: totals.expense,
      savings: savings,
      previousIncome: previousTotals.income,
      previousExpense: previousTotals.expense,
      previousSavings: previousSavings,
      savingsDelta: savings - previousSavings,
      savingsRate: savingsRate,
      expenseChangePercent: expenseChangePercent,
      topGrowingCategory: _topGrowingCategory(
        current: _expensesByCategory(closedTransactions),
        previous: _expensesByCategory(previousTransactions),
        categoriesById: categoriesById,
      ),
      biggestExpense: _biggestExpense(
        closedTransactions,
        categoriesById,
      ),
      goalsProgress: _goalsProgress(goals, previousGoalSavedMap),
      balanceHistory: _balanceHistory(closed, last6MonthsStats),
      transactionCount: closedTransactions.length,
      hasData: closedTransactions.isNotEmpty,
    );
  }

  /// Carrega os dados locais, calcula o fechamento e guarda o snapshot do mês.
  ///
  /// Quando [targetClosedMonth] é nulo, usa o mês anterior ao atual.
  Future<MonthlyWrapped> loadOrCompute(DateTime? targetClosedMonth) async {
    final now = DateTime.now();
    final closed = _normalizeMonth(
      targetClosedMonth ?? DateTime(now.year, now.month - 1, 1),
    );
    final previous = DateTime(closed.year, closed.month - 1, 1);
    final historyStart = DateTime(closed.year, closed.month - 5, 1);
    final nextMonth = DateTime(closed.year, closed.month + 1, 1);
    final end = nextMonth.subtract(const Duration(milliseconds: 1));

    final transactions = await _transactionsRepository.getTransactions(
      startDate: historyStart,
      endDate: end,
      limit: 20000,
    );
    final categories = await _categoriesRepository.getCategories();
    final goals = await _goalsRepository.getGoals();
    final stats = await _transactionsRepository.getMonthlyStats(
      months: 6,
      since: historyStart,
      until: end,
    );
    final previousGoalSavedMap = await _readGoalSnapshot(previous);

    final wrapped = buildWrapped(
      closedMonth: closed,
      transactions: transactions,
      categoriesById: {
        for (final category in categories) category.id: category
      },
      goals: goals,
      previousGoalSavedMap: previousGoalSavedMap,
      last6MonthsStats: stats,
    );

    await _saveSnapshot(closed, wrapped);
    return wrapped;
  }

  static ({double income, double expense}) _totalsFor(
    List<Transaction> transactions,
  ) {
    var income = 0.0;
    var expense = 0.0;
    for (final transaction in transactions) {
      if (transaction.isExpense) {
        expense += transaction.amount;
      } else {
        income += transaction.amount;
      }
    }
    return (income: income, expense: expense);
  }

  static List<Transaction> _transactionsInMonth(
    List<Transaction> transactions,
    DateTime month,
  ) {
    final start = _normalizeMonth(month);
    final end = DateTime(start.year, start.month + 1, 1);
    return [
      for (final transaction in transactions)
        if (!transaction.date.isBefore(start) && transaction.date.isBefore(end))
          transaction,
    ];
  }

  static Map<String, double> _expensesByCategory(
    List<Transaction> transactions,
  ) {
    final totals = <String, double>{};
    for (final transaction in transactions) {
      if (!transaction.isExpense) continue;
      final key = transaction.categoryId ?? _uncategorizedKey;
      totals.update(
        key,
        (value) => value + transaction.amount,
        ifAbsent: () => transaction.amount,
      );
    }
    return totals;
  }

  static WrappedCategoryGrowth? _topGrowingCategory({
    required Map<String, double> current,
    required Map<String, double> previous,
    required Map<String, Category> categoriesById,
  }) {
    WrappedCategoryGrowth? best;
    for (final entry in current.entries) {
      final previousAmount = previous[entry.key] ?? 0;
      final delta = entry.value - previousAmount;
      if (delta <= 0) continue;
      if (best != null && delta <= best.deltaAmount) continue;

      final category = categoriesById[entry.key];
      best = WrappedCategoryGrowth(
        categoryId: entry.key,
        categoryName: category?.name ??
            (entry.key == _uncategorizedKey ? 'Sem categoria' : 'Outros'),
        categoryColor: category?.color ?? 0xFFB8B8B8,
        currentAmount: entry.value,
        previousAmount: previousAmount,
        deltaAmount: delta,
        percentChange:
            previousAmount > 0 ? (delta / previousAmount) * 100 : null,
      );
    }
    return best;
  }

  static WrappedHighlightTransaction? _biggestExpense(
    List<Transaction> transactions,
    Map<String, Category> categoriesById,
  ) {
    Transaction? biggest;
    for (final transaction in transactions) {
      if (!transaction.isExpense) continue;
      if (biggest == null || transaction.amount > biggest.amount) {
        biggest = transaction;
      }
    }
    if (biggest == null) return null;

    final categoryId = biggest.categoryId ?? _uncategorizedKey;
    final category = categoriesById[categoryId];
    return WrappedHighlightTransaction(
      id: biggest.id,
      description: biggest.description,
      amount: biggest.amount,
      date: biggest.date,
      categoryName: category?.name ??
          (biggest.categoryId == null ? 'Sem categoria' : 'Outros'),
    );
  }

  static List<WrappedGoalProgress> _goalsProgress(
    List<Goal> goals,
    Map<String, double>? previousGoalSavedMap,
  ) {
    return [
      for (final goal in goals)
        WrappedGoalProgress(
          goalId: goal.id,
          name: goal.name,
          targetAmount: goal.targetAmount,
          savedAmount: goal.savedAmount,
          percentComplete: goal.targetAmount > 0
              ? (goal.savedAmount / goal.targetAmount) * 100
              : 0,
          deltaFromPreviousMonth: previousGoalSavedMap != null &&
                  previousGoalSavedMap.containsKey(goal.id)
              ? goal.savedAmount - previousGoalSavedMap[goal.id]!
              : null,
        ),
    ];
  }

  static List<WrappedBalancePoint> _balanceHistory(
    DateTime closed,
    List<MonthlyStats> stats,
  ) {
    final byMonth = {for (final stat in stats) stat.month: stat};
    return [
      for (var offset = 5; offset >= 0; offset--)
        () {
          final month = DateTime(closed.year, closed.month - offset, 1);
          final key = _monthKey(month);
          final stat = byMonth[key];
          return WrappedBalancePoint(
            monthKey: key,
            label: _shortLabel(month),
            income: stat?.income ?? 0,
            expense: stat?.expense ?? 0,
            balance: stat?.balance ?? 0,
          );
        }(),
    ];
  }

  Future<Map<String, double>?> _readGoalSnapshot(DateTime month) async {
    final row = await (_db.select(_db.appSettings)
          ..where((setting) => setting.key.equals(_snapshotKey(month))))
        .getSingleOrNull();
    final raw = row?.value;
    if (raw == null || raw.trim().isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final goalSaved = decoded['goalSaved'];
      if (goalSaved is! Map) return null;
      return {
        for (final entry in goalSaved.entries)
          if (entry.value is num)
            entry.key.toString(): (entry.value as num).toDouble(),
      };
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveSnapshot(
    DateTime month,
    MonthlyWrapped wrapped,
  ) async {
    final payload = <String, dynamic>{
      'month': _monthKey(month),
      'savedAt': DateTime.now().toIso8601String(),
      'goalSaved': {
        for (final goal in wrapped.goalsProgress) goal.goalId: goal.savedAmount,
      },
    };

    await _db.into(_db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion(
            key: Value(_snapshotKey(month)),
            value: Value(jsonEncode(payload)),
            isSynced: const Value(false),
          ),
        );
  }

  static DateTime _normalizeMonth(DateTime month) =>
      DateTime(month.year, month.month, 1);

  static String _monthKey(DateTime month) =>
      '${month.year}-${month.month.toString().padLeft(2, '0')}';

  static String _snapshotKey(DateTime month) =>
      '$_snapshotPrefix${_monthKey(month)}';

  static String _shortLabel(DateTime month) =>
      '${_shortMonthNames[month.month - 1]}/${month.year.toString().substring(2)}';
}
