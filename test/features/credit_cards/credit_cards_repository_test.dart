import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:gastos_app/core/database/app_database.dart';
import 'package:gastos_app/core/sync/sync_service.dart';
import 'package:gastos_app/features/credit_cards/models/credit_card_model.dart';
import 'package:gastos_app/features/credit_cards/repository/credit_cards_repository.dart';
import 'package:gastos_app/features/planning/models/planning_models.dart';
import 'package:gastos_app/features/planning/repository/planning_repository.dart';

class _MockSyncService extends Mock implements SyncService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _MockSyncService syncService;
  late CreditCardsRepository cardsRepo;
  late PlanningRepository planningRepo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    syncService = _MockSyncService();
    when(() => syncService.push()).thenAnswer((_) async => const SyncOutcome());
    when(() => syncService.tombstone(any(), any())).thenAnswer((_) async {});
    when(() => syncService.clearTombstone(any(), any()))
        .thenAnswer((_) async {});

    cardsRepo = CreditCardsRepository(database: db, syncService: syncService);
    planningRepo = PlanningRepository(database: db, syncService: syncService);
  });

  tearDown(() async {
    await db.close();
  });

  group('CreditCardItem model', () {
    test('displayName retorna apenas o nome, sem dados confidenciais', () {
      const card = CreditCardItem(
        id: 'c1',
        name: 'Nubank Roxinho',
        color: 0xFF8A05BE,
      );
      expect(card.displayName, equals('Nubank Roxinho'));
      expect(card.lastFourDigits, isEmpty);
      expect(card.brand, isEmpty);
    });
  });

  group('CreditCardsRepository - Fatura Total', () {
    test('salva e recupera valor total da fatura para o mês', () async {
      final month = DateTime(2026, 11, 1);
      expect(await cardsRepo.getCardInvoiceAmount('card-1', month), 0.0);

      await cardsRepo.setCardInvoiceAmount('card-1', month, 1500.50);
      expect(await cardsRepo.getCardInvoiceAmount('card-1', month), 1500.50);

      // Zerar valor remove do banco e registra tombstone
      await cardsRepo.setCardInvoiceAmount('card-1', month, 0.0);
      expect(await cardsRepo.getCardInvoiceAmount('card-1', month), 0.0);
      verify(() => syncService.tombstone(
          'app_setting', 'card_invoice_card-1_2026_11')).called(1);

      // Salvar novamente limpa tombstone e marca fatura paga / desmarca
      await cardsRepo.setCardInvoiceAmount('card-1', month, 900.0);
      verify(() => syncService.clearTombstone(
          'app_setting', 'card_invoice_card-1_2026_11')).called(2);

      await cardsRepo.setInvoicePaid('card-1', month, true);
      expect(await cardsRepo.isInvoicePaid('card-1', month), isTrue);
      verify(() => syncService.clearTombstone(
          'app_setting', 'card_invoice_paid_card-1_2026_11')).called(1);

      await cardsRepo.setInvoicePaid('card-1', month, false);
      expect(await cardsRepo.isInvoicePaid('card-1', month), isFalse);
      verify(() => syncService.tombstone(
          'app_setting', 'card_invoice_paid_card-1_2026_11')).called(1);
    });
  });

  group('PlanningRepository - Diferença de fatura na categoria Não informada', () {
    test('não soma a diferença da fatura aos gastos lançados', () async {
      final month = DateTime(2026, 11, 1);

      // Cria cartão
      await cardsRepo.createCreditCard(const CreditCardItem(
        id: 'card-abc',
        name: 'Inter',
        color: 0xFFFF7A00,
        closingDay: 25,
        dueDay: 5,
      ));

      // Lança transação no cartão de R$ 300 numa categoria qualquer
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-1',
        userId: 'u1',
        amount: 300.0,
        description: 'Mercado',
        date: DateTime(2026, 11, 10),
        creditCardId: const Value('card-abc'),
        categoryId: const Value('cat-mercado'),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      // Fatura total informada pelo usuário: R$ 500.00
      await cardsRepo.setCardInvoiceAmount('card-abc', month, 500.0);

      final spent = await planningRepo.getSpentByCategory(month, scope: BudgetScope.individual);

      expect(spent['cat-mercado'], equals(300.0));
      // A fatura é um valor de conferência; não entra como gasto.
      expect(spent.containsKey('nao_informada'), isFalse);
      expect(spent.values.fold<double>(0, (s, v) => s + v), equals(300.0));
    });

    test('não gera categoria nao_informada se fatura <= gastos lançados', () async {
      final month = DateTime(2026, 11, 1);

      await cardsRepo.createCreditCard(const CreditCardItem(
        id: 'card-xyz',
        name: 'Nubank',
        color: 0xFF8A05BE,
        closingDay: 25,
      ));

      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-2',
        userId: 'u1',
        amount: 400.0,
        description: 'Padaria',
        date: DateTime(2026, 11, 15),
        creditCardId: const Value('card-xyz'),
        categoryId: const Value('cat-padaria'),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      // Fatura informada menor ou igual aos gastos lançados (400)
      await cardsRepo.setCardInvoiceAmount('card-xyz', month, 350.0);

      final spent = await planningRepo.getSpentByCategory(month, scope: BudgetScope.individual);

      expect(spent['cat-padaria'], equals(400.0));
      expect(spent.containsKey('nao_informada'), isFalse);
    });

    test('isolamento por cartão: diferença de um cartão não afeta outro cartão', () async {
      final month = DateTime(2026, 11, 1);

      await cardsRepo.createCreditCard(const CreditCardItem(
        id: 'card-1',
        name: 'Nubank',
        color: 0xFF8A05BE,
        closingDay: 25,
      ));

      await cardsRepo.createCreditCard(const CreditCardItem(
        id: 'card-2',
        name: 'Inter',
        color: 0xFFFF7A00,
        closingDay: 25,
      ));

      // Card 1: 300 gastos lançados, fatura de 500 (diferença de 200)
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-c1',
        userId: 'u1',
        amount: 300.0,
        description: 'Supermercado',
        date: DateTime(2026, 11, 10),
        creditCardId: const Value('card-1'),
        categoryId: const Value('cat-mercado'),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
      await cardsRepo.setCardInvoiceAmount('card-1', month, 500.0);

      // Card 2: 150 gastos lançados, sem fatura manual informada
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-c2',
        userId: 'u1',
        amount: 150.0,
        description: 'Farmácia',
        date: DateTime(2026, 11, 12),
        creditCardId: const Value('card-2'),
        categoryId: const Value('cat-saude'),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      final spent = await planningRepo.getSpentByCategory(month, scope: BudgetScope.individual);

      expect(spent['cat-mercado'], equals(300.0));
      expect(spent['cat-saude'], equals(150.0));
      expect(spent.containsKey('nao_informada'), isFalse);

      final totalSpent = spent.values.fold<double>(0, (s, v) => s + v);
      // Somente as compras lançadas: 300 + 150 = 450.
      expect(totalSpent, equals(450.0));
    });
  });

  group('CreditCardsRepository - Projeção de Faturas e Parcelas', () {
    late AppDatabase db;
    late _MockSyncService syncService;
    late CreditCardsRepository repo;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      syncService = _MockSyncService();
      when(() => syncService.push()).thenAnswer((_) async => const SyncOutcome());
      when(() => syncService.tombstone(any(), any())).thenAnswer((_) async {});
      when(() => syncService.clearTombstone(any(), any()))
          .thenAnswer((_) async {});

      repo = CreditCardsRepository(database: db, syncService: syncService);

      await repo.createCreditCard(const CreditCardItem(
        id: 'card-1',
        name: 'Nubank',
        color: 0xFF8A05BE,
        closingDay: 25,
        dueDay: 5,
        limitAmount: 5000.0,
      ));
    });

    tearDown(() async => db.close());

    test('getFutureInvoicesForecast separa parcelas comprometidas e outros gastos em 12 meses', () async {
      final startMonth = DateTime(2026, 11, 1);
      const groupId = 'installment-group-1';

      // Parcelado em 3x: nov, dez, jan
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-parc-1',
        userId: 'u1',
        amount: 100.0,
        description: 'TV Parcelada',
        date: DateTime(2026, 11, 10),
        creditCardId: const Value('card-1'),
        isInstallment: const Value(true),
        installmentNumber: const Value(1),
        totalInstallments: const Value(3),
        installmentGroupId: const Value(groupId),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-parc-2',
        userId: 'u1',
        amount: 100.0,
        description: 'TV Parcelada',
        date: DateTime(2026, 12, 10),
        creditCardId: const Value('card-1'),
        isInstallment: const Value(true),
        installmentNumber: const Value(2),
        totalInstallments: const Value(3),
        installmentGroupId: const Value(groupId),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-parc-3',
        userId: 'u1',
        amount: 100.0,
        description: 'TV Parcelada',
        date: DateTime(2027, 1, 10),
        creditCardId: const Value('card-1'),
        isInstallment: const Value(true),
        installmentNumber: const Value(3),
        totalInstallments: const Value(3),
        installmentGroupId: const Value(groupId),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      // Gasto avulso em dezembro
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-avulso',
        userId: 'u1',
        amount: 250.0,
        description: 'Presente',
        date: DateTime(2026, 12, 15),
        creditCardId: const Value('card-1'),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      final forecast = await repo.getFutureInvoicesForecast(
        cardId: 'card-1',
        startMonth: startMonth,
        numberOfMonths: 12,
      );

      expect(forecast.length, equals(12));

      final nov = forecast.firstWhere((f) => f.month == DateTime(2026, 11, 1));
      final dec = forecast.firstWhere((f) => f.month == DateTime(2026, 12, 1));
      final jan = forecast.firstWhere((f) => f.month == DateTime(2027, 1, 1));

      expect(nov.spent, equals(100.0));
      expect(nov.committedInstallments, equals(100.0));
      expect(nov.otherSpent, equals(0.0));

      expect(dec.spent, equals(350.0));
      expect(dec.committedInstallments, equals(100.0));
      expect(dec.otherSpent, equals(250.0));

      expect(jan.spent, equals(100.0));
      expect(jan.committedInstallments, equals(100.0));
      expect(jan.otherSpent, equals(0.0));
    });
  });
}
