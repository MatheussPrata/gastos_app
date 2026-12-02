import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:kuanto_app/core/database/app_database.dart'
    show AppDatabase, Goal;
import 'package:kuanto_app/core/sync/sync_service.dart';
import 'package:kuanto_app/features/categories/models/category_models.dart';
import 'package:kuanto_app/features/categories/repository/categories_repository.dart';
import 'package:kuanto_app/features/goals/repository/goals_repository.dart';
import 'package:kuanto_app/features/insights/services/monthly_wrapped_service.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart'
    hide Category;
import 'package:kuanto_app/features/transactions/repository/transactions_repository.dart';

class _MockSyncService extends Mock implements SyncService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _MockSyncService syncService;
  late MonthlyWrappedService service;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    syncService = _MockSyncService();
    service = MonthlyWrappedService(
      database: db,
      transactionsRepository:
          TransactionsRepository(database: db, syncService: syncService),
      categoriesRepository:
          CategoriesRepository(database: db, syncService: syncService),
      goalsRepository: GoalsRepository(database: db, syncService: syncService),
    );
  });

  tearDown(() async {
    await db.close();
  });

  final categoriesById = <String, Category>{
    'cat-home': const Category(
      id: 'cat-home',
      name: 'Moradia',
      color: 0xFF43AA8B,
      icon: 'home',
    ),
    'cat-food': const Category(
      id: 'cat-food',
      name: 'Mercado',
      color: 0xFFF9C74F,
      icon: 'shopping_basket',
    ),
    'cat-fun': const Category(
      id: 'cat-fun',
      name: 'Lazer',
      color: 0xFF577590,
      icon: 'sports_esports',
    ),
  };

  group('MonthlyWrappedService - cálculos', () {
    test('calcula receitas, despesas, economia, taxa e deltas vs mês anterior',
        () {
      final wrapped = service.buildWrapped(
        closedMonth: DateTime(2026, 11, 1),
        transactions: _monthTransactions(),
        categoriesById: categoriesById,
        goals: const [],
        last6MonthsStats: const [],
      );

      expect(wrapped.closedMonth, DateTime(2026, 11, 1));
      expect(wrapped.previousMonth, DateTime(2026, 10, 1));

      expect(wrapped.income, 5000);
      expect(wrapped.expense, 3000);
      expect(wrapped.savings, 2000);
      expect(wrapped.savingsRate, closeTo(0.4, 0.0001));

      expect(wrapped.previousIncome, 4000);
      expect(wrapped.previousExpense, 2500);
      expect(wrapped.previousSavings, 1500);
      expect(wrapped.savingsDelta, 500);
      expect(wrapped.expenseChangePercent, closeTo(20, 0.0001));
      expect(wrapped.transactionCount, 3);
      expect(wrapped.hasData, isTrue);
    });

    test('seleciona categoria que mais cresceu e maior gasto único', () {
      final wrapped = service.buildWrapped(
        closedMonth: DateTime(2026, 11, 1),
        transactions: _monthTransactions(),
        categoriesById: categoriesById,
        goals: const [],
        last6MonthsStats: const [],
      );

      final growth = wrapped.topGrowingCategory;
      expect(growth, isNotNull);
      expect(growth!.categoryId, 'cat-home');
      expect(growth.categoryName, 'Moradia');
      expect(growth.currentAmount, 2000);
      expect(growth.previousAmount, 1000);
      expect(growth.deltaAmount, 1000);
      expect(growth.percentChange, closeTo(100, 0.0001));

      final biggest = wrapped.biggestExpense;
      expect(biggest, isNotNull);
      expect(biggest!.description, 'Aluguel');
      expect(biggest.amount, 2000);
      expect(biggest.categoryName, 'Moradia');
    });

    test('não escolhe categoria em queda como a que mais cresceu', () {
      final wrapped = service.buildWrapped(
        closedMonth: DateTime(2026, 11, 1),
        transactions: [
          _tx('nov-a', 900, DateTime(2026, 11, 5), categoryId: 'cat-home'),
          _tx('oct-a', 1000, DateTime(2026, 10, 5), categoryId: 'cat-home'),
          _tx('nov-b', 200, DateTime(2026, 11, 6), categoryId: 'cat-food'),
          _tx('oct-b', 100, DateTime(2026, 10, 6), categoryId: 'cat-food'),
        ],
        categoriesById: categoriesById,
        goals: const [],
        last6MonthsStats: const [],
      );

      final growth = wrapped.topGrowingCategory;
      expect(growth, isNotNull);
      expect(growth!.categoryId, 'cat-food');
      expect(growth.deltaAmount, 100);
      expect(growth.percentChange, closeTo(100, 0.0001));
    });

    test('progresso das metas com e sem snapshot anterior', () {
      final goals = [
        _goal(id: 'goal-1', name: 'Reserva', target: 5000, saved: 1500),
        _goal(id: 'goal-2', name: 'Viagem', target: 1000, saved: 500),
      ];

      final withSnapshot = service.buildWrapped(
        closedMonth: DateTime(2026, 11, 1),
        transactions: const [],
        categoriesById: const {},
        goals: goals,
        previousGoalSavedMap: const {'goal-1': 1000},
        last6MonthsStats: const [],
      );

      expect(withSnapshot.goalsProgress, hasLength(2));
      final reserva =
          withSnapshot.goalsProgress.firstWhere((g) => g.goalId == 'goal-1');
      expect(reserva.percentComplete, closeTo(30, 0.0001));
      expect(reserva.deltaFromPreviousMonth, 500);

      final viagem =
          withSnapshot.goalsProgress.firstWhere((g) => g.goalId == 'goal-2');
      expect(viagem.percentComplete, closeTo(50, 0.0001));
      expect(viagem.deltaFromPreviousMonth, isNull);

      final withoutSnapshot = service.buildWrapped(
        closedMonth: DateTime(2026, 11, 1),
        transactions: const [],
        categoriesById: const {},
        goals: goals,
        last6MonthsStats: const [],
      );
      expect(
        withoutSnapshot.goalsProgress
            .every((g) => g.deltaFromPreviousMonth == null),
        isTrue,
      );
    });

    test('histórico de saldo cobre os últimos 6 meses, inclusive vazios', () {
      final wrapped = service.buildWrapped(
        closedMonth: DateTime(2026, 11, 1),
        transactions: const [],
        categoriesById: const {},
        goals: const [],
        last6MonthsStats: const [
          MonthlyStats(
            month: '2026-09',
            income: 1000,
            expense: 800,
            balance: 200,
          ),
          MonthlyStats(
            month: '2026-11',
            income: 5000,
            expense: 3000,
            balance: 2000,
          ),
        ],
      );

      expect(wrapped.balanceHistory, hasLength(6));
      expect(
        wrapped.balanceHistory.map((p) => p.monthKey).toList(),
        [
          '2026-06',
          '2026-07',
          '2026-08',
          '2026-09',
          '2026-10',
          '2026-11',
        ],
      );
      expect(wrapped.balanceHistory.first.label, 'Jun/26');

      final september = wrapped.balanceHistory[3];
      expect(september.income, 1000);
      expect(september.expense, 800);
      expect(september.balance, 200);

      final october = wrapped.balanceHistory[4];
      expect(october.income, 0);
      expect(october.expense, 0);
      expect(october.balance, 0);

      final november = wrapped.balanceHistory.last;
      expect(november.label, 'Nov/26');
      expect(november.balance, 2000);
    });

    test('mês vazio retorna hasData == false e sem destaques', () {
      final wrapped = service.buildWrapped(
        closedMonth: DateTime(2026, 12, 1),
        transactions: const [],
        categoriesById: const {},
        goals: const [],
        last6MonthsStats: const [],
      );

      expect(wrapped.hasData, isFalse);
      expect(wrapped.transactionCount, 0);
      expect(wrapped.income, 0);
      expect(wrapped.expense, 0);
      expect(wrapped.savings, 0);
      expect(wrapped.savingsRate, 0);
      expect(wrapped.expenseChangePercent, isNull);
      expect(wrapped.topGrowingCategory, isNull);
      expect(wrapped.biggestExpense, isNull);
      expect(wrapped.hasHighlights, isFalse);
      expect(wrapped.balanceHistory, hasLength(6));
      expect(wrapped.balanceHistory.every((p) => p.balance == 0), isTrue);
    });
  });
}

List<Transaction> _monthTransactions() {
  return [
    _tx('nov-income', 5000, DateTime(2026, 11, 1), isExpense: false),
    _tx(
      'nov-home',
      2000,
      DateTime(2026, 11, 5),
      categoryId: 'cat-home',
      description: 'Aluguel',
    ),
    _tx(
      'nov-food',
      1000,
      DateTime(2026, 11, 10),
      categoryId: 'cat-food',
      description: 'Mercado',
    ),
    _tx('oct-income', 4000, DateTime(2026, 10, 1), isExpense: false),
    _tx(
      'oct-home',
      1000,
      DateTime(2026, 10, 5),
      categoryId: 'cat-home',
      description: 'Aluguel',
    ),
    _tx(
      'oct-food',
      1500,
      DateTime(2026, 10, 10),
      categoryId: 'cat-food',
      description: 'Mercado',
    ),
  ];
}

Transaction _tx(
  String id,
  double amount,
  DateTime date, {
  String? categoryId,
  bool isExpense = true,
  String description = 'Transação',
}) {
  return Transaction(
    id: id,
    userId: 'user-1',
    amount: amount,
    description: description,
    date: date,
    categoryId: categoryId,
    isExpense: isExpense,
    createdAt: date,
    updatedAt: date,
  );
}

Goal _goal({
  required String id,
  required String name,
  required double target,
  required double saved,
}) {
  return Goal(
    id: id,
    name: name,
    targetAmount: target,
    savedAmount: saved,
    color: 0xFF2EC4B6,
    isArchived: false,
    isSynced: false,
    createdAt: DateTime(2026, 1, 1),
  );
}
