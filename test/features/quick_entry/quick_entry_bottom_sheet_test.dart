import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_app/features/auth/models/auth_models.dart';
import 'package:gastos_app/features/auth/repository/auth_repository.dart';
import 'package:gastos_app/features/categories/models/category_models.dart'
    as cat;
import 'package:gastos_app/features/categories/provider/categories_provider.dart';
import 'package:gastos_app/features/categories/repository/categories_repository.dart'
    as cat_repo;
import 'package:gastos_app/features/credit_cards/models/credit_card_model.dart';
import 'package:gastos_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:gastos_app/features/credit_cards/repository/credit_cards_repository.dart'
    as card_repo;
import 'package:gastos_app/features/planning/models/planning_models.dart';
import 'package:gastos_app/features/planning/repository/planning_repository.dart'
    as plan_repo;
import 'package:gastos_app/features/quick_entry/ui/widgets/quick_entry_bottom_sheet.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart';
import 'package:gastos_app/features/transactions/provider/transactions_provider.dart';
import 'package:gastos_app/features/transactions/repository/transactions_repository.dart'
    as tx_repo;
import 'package:mocktail/mocktail.dart';

class _MockCategoriesRepository extends Mock
    implements cat_repo.CategoriesRepository {}

class _MockCreditCardsRepository extends Mock
    implements card_repo.CreditCardsRepository {}

class _MockTransactionsRepository extends Mock
    implements tx_repo.TransactionsRepository {}

class _MockPlanningRepository extends Mock
    implements plan_repo.PlanningRepository {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _FixedCategoriesNotifier extends CategoriesListNotifier {
  _FixedCategoriesNotifier(
    this._categories,
    cat_repo.CategoriesRepository repo,
  ) : super(repo) {
    state = AsyncValue.data(_categories);
  }

  final List<cat.Category> _categories;
}

class _FixedCreditCardsNotifier extends CreditCardsNotifier {
  _FixedCreditCardsNotifier(
    this._cards,
    card_repo.CreditCardsRepository repo,
  ) : super(repo) {
    state = AsyncValue.data(_cards);
  }

  final List<CreditCardItem> _cards;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final fallbackTransaction = Transaction(
    id: '',
    userId: '',
    amount: 0,
    description: '',
    date: DateTime(2026, 1, 1),
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  setUpAll(() {
    registerFallbackValue(fallbackTransaction);
    registerFallbackValue(BudgetScope.individual);
  });

  final user = User(
    id: 'user-1',
    email: 'teste@example.com',
    username: 'Teste',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  final categories = [
    const cat.Category(
      id: 'cat-food',
      name: 'Alimentação',
      color: 0xFFFF6B6B,
      icon: 'restaurant',
      isDefault: true,
      isExpenseDefault: true,
    ),
    const cat.Category(
      id: 'cat-salary',
      name: 'Salário',
      color: 0xFF43A047,
      icon: 'payments',
      isDefault: true,
      isExpenseDefault: false,
    ),
  ];

  final cards = [
    const CreditCardItem(id: 'card-1', name: 'Nubank', color: 0xFF820AD1),
  ];

  late _MockCategoriesRepository categoriesRepo;
  late _MockCreditCardsRepository cardsRepo;
  late _MockTransactionsRepository transactionsRepo;
  late _MockPlanningRepository planningRepo;
  late _MockAuthRepository authRepo;

  setUp(() {
    categoriesRepo = _MockCategoriesRepository();
    cardsRepo = _MockCreditCardsRepository();
    transactionsRepo = _MockTransactionsRepository();
    planningRepo = _MockPlanningRepository();
    authRepo = _MockAuthRepository();

    when(categoriesRepo.seedDefaultCategories).thenAnswer((_) async {});
    when(
      () => categoriesRepo.getCategories(
        forceRefresh: any(named: 'forceRefresh'),
      ),
    ).thenAnswer((_) async => categories);
    when(cardsRepo.getCreditCards).thenAnswer((_) async => cards);
    when(transactionsRepo.getTransactions).thenAnswer((_) async => const []);
    when(() => transactionsRepo.createTransaction(any())).thenAnswer(
      (invocation) async => [
        invocation.positionalArguments.first as Transaction,
      ],
    );
    when(
      () => planningRepo.checkAndCreateAlertsInBackground(
        month: any(named: 'month'),
        scope: any(named: 'scope'),
      ),
    ).thenReturn(null);
    when(authRepo.isLoggedIn).thenAnswer((_) async => true);
    when(authRepo.isGuestMode).thenAnswer((_) async => false);
    when(authRepo.getStoredUser).thenAnswer((_) async => user);
    when(authRepo.refreshToken).thenAnswer((_) async => true);
  });

  Future<void> pumpSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          categoriesListProvider.overrideWith(
            (ref) => _FixedCategoriesNotifier(categories, categoriesRepo),
          ),
          creditCardsProvider.overrideWith(
            (ref) => _FixedCreditCardsNotifier(cards, cardsRepo),
          ),
          transactionsListProvider.overrideWith((ref) => Future.value(const []),
          ),
          tx_repo.transactionsRepositoryProvider
              .overrideWithValue(transactionsRepo),
          plan_repo.planningRepositoryProvider.overrideWithValue(planningRepo),
          authRepositoryProvider.overrideWithValue(authRepo),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showQuickEntryBottomSheet(context),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  group('QuickEntryBottomSheet', () {
    testWidgets('exibe campo e preview ao vivo ao digitar', (tester) async {
      await pumpSheet(tester);

      expect(find.text('Lançamento rápido'), findsOneWidget);
      expect(find.text('Ex: Almoço 38,50 no Nubank'), findsOneWidget);

      await tester.enterText(
        find.byType(TextField),
        'Almoço 38,50 no Nubank',
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(Chip),
          matching: find.textContaining('38,50'),
        ),
        findsOneWidget,
      );
      expect(find.text('Alimentação'), findsOneWidget);
      expect(find.text('Cartão de Crédito • Nubank'), findsOneWidget);
    });

    testWidgets('alterna entre despesa e receita pelo chip', (tester) async {
      await pumpSheet(tester);

      await tester.enterText(find.byType(TextField), 'Salário 5000 pix');
      await tester.pumpAndSettle();

      expect(find.text('Receita'), findsOneWidget);
      expect(find.text('Salário'), findsOneWidget);

      await tester.tap(find.text('Receita'));
      await tester.pumpAndSettle();

      expect(find.text('Despesa'), findsOneWidget);
    });

    testWidgets('salva transação ao tocar em Salvar', (tester) async {
      await pumpSheet(tester);

      await tester.enterText(find.byType(TextField), 'Uber 25');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      verify(() => transactionsRepo.createTransaction(any())).called(1);
    });

    testWidgets('não salva sem descrição ou valor', (tester) async {
      await pumpSheet(tester);

      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      verifyNever(() => transactionsRepo.createTransaction(any()));
      expect(
        find.text('Informe uma descrição e um valor maior que zero.'),
        findsOneWidget,
      );
    });
  });
}
