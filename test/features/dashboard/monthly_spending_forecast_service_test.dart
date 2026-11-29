import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gastos_app/core/database/app_database.dart' as app_db;
import 'package:gastos_app/core/sync/sync_service.dart';
import 'package:gastos_app/features/credit_cards/models/credit_card_model.dart';
import 'package:gastos_app/features/credit_cards/repository/credit_cards_repository.dart';
import 'package:gastos_app/features/dashboard/services/monthly_spending_forecast_service.dart';
import 'package:gastos_app/features/planning/models/planning_models.dart';
import 'package:gastos_app/features/planning/repository/planning_repository.dart';
import 'package:gastos_app/features/recurring/repository/recurring_repository.dart';
import 'package:mocktail/mocktail.dart';

class _MockSyncService extends Mock implements SyncService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late app_db.AppDatabase db;
  late _MockSyncService syncService;
  late PlanningRepository planningRepo;
  late CreditCardsRepository cardsRepo;
  late RecurringRepository recurringRepo;
  late MonthlySpendingForecastService service;

  setUp(() {
    db = app_db.AppDatabase.forTesting(NativeDatabase.memory());
    syncService = _MockSyncService();
    when(() => syncService.push()).thenAnswer((_) async => const SyncOutcome());
    when(() => syncService.tombstone(any(), any())).thenAnswer((_) async {});
    when(() => syncService.clearTombstone(any(), any()))
        .thenAnswer((_) async {});

    planningRepo = PlanningRepository(database: db, syncService: syncService);
    cardsRepo = CreditCardsRepository(database: db, syncService: syncService);
    recurringRepo = RecurringRepository(database: db, syncService: syncService);

    service = MonthlySpendingForecastService(
      database: db,
      planningRepository: planningRepo,
      creditCardsRepository: cardsRepo,
      recurringRepository: recurringRepo,
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('MonthlySpendingForecastService', () {
    test('com plano manual usa o maior entre renda manual e real', () async {
      final month = DateTime(2026, 11, 1);
      final now = DateTime(2026, 11, 15);

      // Plano manual de R$ 5.000 com orçamento de R$ 4.000 (50% reserva = R$ 2.000)
      await _insertPlan(
        db,
        month: month,
        manualIncome: 5000,
        monthlyBudget: 4000,
        categories: const [
          CategoryBudget(
            categoryId: 'cat-1',
            categoryName: 'Moradia',
            categoryColor: 0xFF000000,
            categoryIcon: 'home',
            percentage: 50,
          ),
        ],
      );

      // Renda real de R$ 3.000 => deve perder para o manual.
      await _insertTransaction(
        db,
        date: DateTime(2026, 11, 5),
        amount: 3000,
        isExpense: false,
      );

      // Gasto fora cartão de R$ 500
      await _insertTransaction(
        db,
        date: DateTime(2026, 11, 10),
        amount: 500,
        isExpense: true,
      );

      final forecast = await service.calculate(month, now: now);

      expect(forecast.expectedIncome, 5000);
      expect(forecast.actualIncomeSoFar, 3000);
      expect(forecast.nonCardSpentSoFar, 500);
      expect(forecast.reserveAmount, 2000);
      expect(forecast.totalCommitted, 2500);
      expect(forecast.availableForRestOfMonth, 2500);
      expect(forecast.daysRemaining, 16); // 30 - 15 + 1
      expect(forecast.dailySafeLimit, closeTo(156.25, 0.01));
      expect(forecast.isOverBudget, isFalse);
    });

    test('sem plano usa renda real e reserva zero', () async {
      final month = DateTime(2026, 10, 1);
      final now = DateTime(2026, 10, 10);

      await _insertTransaction(
        db,
        date: DateTime(2026, 10, 2),
        amount: 2000,
        isExpense: false,
      );
      await _insertTransaction(
        db,
        date: DateTime(2026, 10, 5),
        amount: 300,
        isExpense: true,
      );

      final forecast = await service.calculate(month, now: now);

      expect(forecast.expectedIncome, 2000);
      expect(forecast.actualIncomeSoFar, 2000);
      expect(forecast.reserveAmount, 0);
      expect(forecast.nonCardSpentSoFar, 300);
      expect(forecast.totalCommitted, 300);
      expect(forecast.availableForRestOfMonth, 1700);
      expect(forecast.daysRemaining, 22); // 31 - 10 + 1
      expect(forecast.dailySafeLimit, closeTo(77.27, 0.01));
    });

    test('anti-dupla-contagem: fatura paga com tx de pagamento não entra', () async {
      final month = DateTime(2026, 11, 1);
      final now = DateTime(2026, 11, 10);

      await cardsRepo.createCreditCard(const CreditCardItem(
        id: 'card-1',
        name: 'Nubank',
        color: 0xFF8A05BE,
        closingDay: 25,
      ));

      // Fatura de R$ 1.000
      await cardsRepo.setCardInvoiceAmount('card-1', month, 1000);
      await cardsRepo.setInvoicePaid('card-1', month, true);

      // Marca que existe uma transação de pagamento vinculada
      await db.into(db.appSettings).insert(
            app_db.AppSettingsCompanion.insert(
              key: 'card_invoice_payment_tx_card-1_2026_11',
              value: 'tx-payment-1',
            ),
          );

      // Gasto fora cartão de R$ 200
      await _insertTransaction(
        db,
        date: DateTime(2026, 11, 5),
        amount: 200,
        isExpense: true,
      );

      final forecast = await service.calculate(month, now: now);

      expect(forecast.paidInvoicesTotal, 0);
      expect(forecast.nonCardSpentSoFar, 200);
      expect(forecast.totalCommitted, 200);
    });

    test('anti-dupla-contagem: fatura paga sem tx de pagamento entra', () async {
      final month = DateTime(2026, 11, 1);
      final now = DateTime(2026, 11, 10);

      await cardsRepo.createCreditCard(const CreditCardItem(
        id: 'card-1',
        name: 'Nubank',
        color: 0xFF8A05BE,
        closingDay: 25,
      ));

      await cardsRepo.setCardInvoiceAmount('card-1', month, 1000);
      await cardsRepo.setInvoicePaid('card-1', month, true);

      final forecast = await service.calculate(month, now: now);

      expect(forecast.paidInvoicesTotal, 1000);
      expect(forecast.totalCommitted, 1000);
    });

    test('recorrentes pendentes entram apenas quando dentro do mês e futuras', () async {
      final month = DateTime(2026, 11, 1);
      final now = DateTime(2026, 11, 15);

      await _insertRecurring(
        db,
        description: 'Netflix',
        amount: 40,
        nextDueDate: DateTime(2026, 11, 20),
        type: 'expense',
      );
      await _insertRecurring(
        db,
        description: 'Gym',
        amount: 100,
        nextDueDate: DateTime(2026, 11, 10), // já passou
        type: 'expense',
      );
      await _insertRecurring(
        db,
        description: 'Salário',
        amount: 3000,
        nextDueDate: DateTime(2026, 11, 25),
        type: 'income',
      );
      await _insertRecurring(
        db,
        description: 'Outro mês',
        amount: 200,
        nextDueDate: DateTime(2026, 12, 1),
        type: 'expense',
      );

      final forecast = await service.calculate(month, now: now);

      expect(forecast.pendingRecurringExpenses, 40);
    });

    test('orçamento estourado reflete saldo negativo e limite diário negativo', () async {
      final month = DateTime(2026, 11, 1);
      final now = DateTime(2026, 11, 5);

      await _insertPlan(
        db,
        month: month,
        manualIncome: 2000,
        monthlyBudget: 1000,
        categories: const [
          CategoryBudget(
            categoryId: 'cat-1',
            categoryName: 'Moradia',
            categoryColor: 0xFF000000,
            categoryIcon: 'home',
            percentage: 100,
          ),
        ],
      );

      await _insertTransaction(
        db,
        date: DateTime(2026, 11, 1),
        amount: 2500,
        isExpense: true,
      );

      final forecast = await service.calculate(month, now: now);

      expect(forecast.isOverBudget, isTrue);
      expect(forecast.availableForRestOfMonth, -500);
      expect(forecast.dailySafeLimit, closeTo(-19.23, 0.01));
    });

    test('mês passado retorna 0 dias restantes e saldo disponível total', () async {
      final month = DateTime(2026, 9, 1);
      final now = DateTime(2026, 11, 10);

      await _insertPlan(
        db,
        month: month,
        manualIncome: 4000,
        monthlyBudget: 3000,
        categories: const [
          CategoryBudget(
            categoryId: 'cat-1',
            categoryName: 'Tudo',
            categoryColor: 0xFF000000,
            categoryIcon: 'category',
            percentage: 50,
          ),
        ],
      );

      await _insertTransaction(
        db,
        date: DateTime(2026, 9, 5),
        amount: 4000,
        isExpense: false,
      );
      await _insertTransaction(
        db,
        date: DateTime(2026, 9, 6),
        amount: 1000,
        isExpense: true,
      );

      final forecast = await service.calculate(month, now: now);

      expect(forecast.isPastMonth, isTrue);
      expect(forecast.daysRemaining, 0);
      expect(forecast.dailySafeLimit, 0);
      expect(forecast.availableForRestOfMonth, 1500);
    });

    test('mês futuro retorna todos os dias do mês', () async {
      final month = DateTime(2026, 12, 1);
      final now = DateTime(2026, 11, 10);

      await _insertPlan(
        db,
        month: month,
        manualIncome: 3000,
        monthlyBudget: 2000,
        categories: const [
          CategoryBudget(
            categoryId: 'cat-1',
            categoryName: 'Tudo',
            categoryColor: 0xFF000000,
            categoryIcon: 'category',
            percentage: 50,
          ),
        ],
      );

      final forecast = await service.calculate(month, now: now);

      expect(forecast.isFutureMonth, isTrue);
      expect(forecast.daysRemaining, 31);
      expect(forecast.totalDaysInMonth, 31);
      expect(forecast.dailySafeLimit, closeTo(64.52, 0.01));
    });
  });
}

Future<void> _insertPlan(
  app_db.AppDatabase db, {
  required DateTime month,
  required double manualIncome,
  required double monthlyBudget,
  required List<CategoryBudget> categories,
}) async {
  final plan = BudgetPlan(
    id: 'plan-${month.year}-${month.month}',
    userId: 'u1',
    month: month,
    manualIncome: manualIncome,
    monthlyBudget: monthlyBudget,
    categories: categories,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  await db.into(db.budgetPlans).insert(
        app_db.BudgetPlansCompanion.insert(
          id: plan.id,
          userId: plan.userId,
          month: plan.month,
          manualIncome: Value(plan.manualIncome),
          monthlyBudget: Value(plan.monthlyBudget),
          categoriesJson: Value(_encodeCategories(plan.categories)),
          notificationsJson: Value(_encodeNotifications(plan.notifications)),
          createdAt: plan.createdAt,
          updatedAt: plan.updatedAt,
        ),
      );
}

Future<void> _insertTransaction(
  app_db.AppDatabase db, {
  required DateTime date,
  required double amount,
  required bool isExpense,
  String? creditCardId,
}) async {
  final id = 'tx-${date.year}-${date.month}-${date.day}-${amount.toStringAsFixed(0)}';
  await db.into(db.transactions).insert(
        app_db.TransactionsCompanion.insert(
          id: id,
          userId: 'u1',
          amount: amount,
          description: isExpense ? 'Despesa' : 'Receita',
          date: date,
          isExpense: Value(isExpense),
          creditCardId: Value(creditCardId),
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );
}

Future<void> _insertRecurring(
  app_db.AppDatabase db, {
  required String description,
  required double amount,
  required DateTime nextDueDate,
  required String type,
}) async {
  final id = 'rec-$description';
  await db.into(db.recurringTransactions).insert(
        app_db.RecurringTransactionsCompanion.insert(
          id: id,
          userId: 'u1',
          description: description,
          amount: amount,
          type: type,
          frequency: 'monthly',
          dayOfMonth: nextDueDate.day,
          startDate: DateTime(2026, 1, 1),
          nextDueDate: nextDueDate,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
}

String _encodeCategories(List<CategoryBudget> categories) {
  final buffer = StringBuffer('[');
  for (var i = 0; i < categories.length; i++) {
    final c = categories[i];
    if (i > 0) buffer.write(',');
    buffer.write('{'
        '"categoryId":"${c.categoryId}",'
        '"categoryName":"${c.categoryName}",'
        '"categoryColor":${c.categoryColor},'
        '"categoryIcon":"${c.categoryIcon}",'
        '"percentage":${c.percentage},'
        '"isActive":${c.isActive},'
        '"sortOrder":${c.sortOrder}'
        '}');
  }
  buffer.write(']');
  return buffer.toString();
}

String _encodeNotifications(NotificationSettings notifications) {
  return '{'
      '"enabled":${notifications.enabled},'
      '"thresholds":[${notifications.thresholds.join(',')}],'
      '"pushNotification":${notifications.pushNotification},'
      '"inAppNotification":${notifications.inAppNotification}'
      '}';
}
