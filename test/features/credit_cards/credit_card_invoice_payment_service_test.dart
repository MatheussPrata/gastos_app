import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:uuid/uuid.dart';

import 'package:gastos_app/core/database/app_database.dart';
import 'package:gastos_app/core/sync/sync_service.dart';
import 'package:gastos_app/features/credit_cards/models/credit_card_model.dart';
import 'package:gastos_app/features/credit_cards/repository/credit_cards_repository.dart';
import 'package:gastos_app/features/credit_cards/services/credit_card_invoice_payment_service.dart';

class _MockSyncService extends Mock implements SyncService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _MockSyncService syncService;
  late CreditCardsRepository cardsRepo;
  late CreditCardInvoicePaymentService service;
  late Uuid uuid;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    syncService = _MockSyncService();
    when(() => syncService.push()).thenAnswer((_) async => const SyncOutcome());
    when(() => syncService.tombstone(any(), any())).thenAnswer((_) async {});
    when(() => syncService.clearTombstone(any(), any()))
        .thenAnswer((_) async {});
    when(() => syncService.currentUserId())
        .thenAnswer((_) async => 'user-1');

    cardsRepo = CreditCardsRepository(database: db, syncService: syncService);
    uuid = const Uuid();
    service = CreditCardInvoicePaymentService(
      database: db,
      creditCardsRepository: cardsRepo,
      syncService: syncService,
      uuid: uuid,
    );
  });

  tearDown(() async => db.close());

  group('getLinkedPaymentTransactionId', () {
    test('retorna null quando não há vínculo', () async {
      final id = await service.getLinkedPaymentTransactionId(
        'card-1',
        DateTime(2026, 11, 1),
      );
      expect(id, isNull);
    });

    test('retorna o id salvo em app_settings', () async {
      await db.into(db.appSettings).insert(AppSettingsCompanion.insert(
        key: 'card_invoice_payment_tx_card-1_2026_11',
        value: 'tx-payment-1',
      ));

      final id = await service.getLinkedPaymentTransactionId(
        'card-1',
        DateTime(2026, 11, 1),
      );
      expect(id, equals('tx-payment-1'));
    });
  });

  group('markInvoicePaid', () {
    setUp(() async {
      await cardsRepo.createCreditCard(const CreditCardItem(
        id: 'card-1',
        name: 'Nubank',
        color: 0xFF8A05BE,
        closingDay: 25,
        dueDay: 10,
      ));
    });

    test('marca fatura como paga e gera transação de pagamento', () async {
      final month = DateTime(2026, 11, 1);

      await service.markInvoicePaid(
        cardId: 'card-1',
        cardName: 'Nubank',
        month: month,
        amount: 1500,
        generateTransaction: true,
        paymentMethod: 'Pix',
      );

      expect(await cardsRepo.isInvoicePaid('card-1', month), isTrue);

      final transactionId = await service.getLinkedPaymentTransactionId(
        'card-1',
        month,
      );
      expect(transactionId, isNotNull);

      final paymentTx = await (db.select(db.transactions)
            ..where((t) => t.id.equals(transactionId!)))
          .getSingleOrNull();
      expect(paymentTx, isNotNull);
      expect(paymentTx!.amount, equals(1500));
      expect(paymentTx.isExpense, isTrue);
      expect(paymentTx.isPaid, isTrue);
      expect(paymentTx.creditCardId, isNull);
      expect(paymentTx.paymentMethod, equals('Pix'));
      expect(paymentTx.description, equals('Fatura Nubank (11/2026)'));
      expect(paymentTx.date, equals(DateTime(2026, 11, 10)));

      verify(() => syncService.push()).called(greaterThanOrEqualTo(1));
    });

    test('idempotente: atualiza transação existente ao marcar novamente', () async {
      final month = DateTime(2026, 11, 1);

      await service.markInvoicePaid(
        cardId: 'card-1',
        cardName: 'Nubank',
        month: month,
        amount: 1000,
        generateTransaction: true,
      );

      final firstId = await service.getLinkedPaymentTransactionId(
        'card-1',
        month,
      );

      await service.markInvoicePaid(
        cardId: 'card-1',
        cardName: 'Nubank',
        month: month,
        amount: 1200,
        generateTransaction: true,
        paymentMethod: 'Débito',
      );

      final secondId = await service.getLinkedPaymentTransactionId(
        'card-1',
        month,
      );
      expect(secondId, equals(firstId));

      final paymentTx = await (db.select(db.transactions)
            ..where((t) => t.id.equals(secondId!)))
          .getSingle();
      expect(paymentTx.amount, equals(1200));
      expect(paymentTx.paymentMethod, equals('Débito'));
    });

    test('não gera transação quando generateTransaction é false', () async {
      final month = DateTime(2026, 11, 1);

      await service.markInvoicePaid(
        cardId: 'card-1',
        cardName: 'Nubank',
        month: month,
        amount: 1500,
        generateTransaction: false,
      );

      expect(await cardsRepo.isInvoicePaid('card-1', month), isTrue);

      final transactionId = await service.getLinkedPaymentTransactionId(
        'card-1',
        month,
      );
      expect(transactionId, isNull);
    });

    test('usa categoria de Cartão de Crédito quando existir', () async {
      await db.into(db.categories).insert(CategoriesCompanion.insert(
        id: 'cat-card',
        name: 'Cartão de Crédito',
        color: 0xFF000000,
        icon: 'credit_card',
      ));

      final month = DateTime(2026, 11, 1);
      await service.markInvoicePaid(
        cardId: 'card-1',
        cardName: 'Nubank',
        month: month,
        amount: 500,
        generateTransaction: true,
      );

      final transactionId = await service.getLinkedPaymentTransactionId(
        'card-1',
        month,
      );
      final paymentTx = await (db.select(db.transactions)
            ..where((t) => t.id.equals(transactionId!)))
          .getSingle();
      expect(paymentTx.categoryId, equals('cat-card'));
    });
  });

  group('unmarkInvoicePaid', () {
    setUp(() async {
      await cardsRepo.createCreditCard(const CreditCardItem(
        id: 'card-1',
        name: 'Nubank',
        color: 0xFF8A05BE,
        closingDay: 25,
        dueDay: 5,
      ));
    });

    test('desmarca fatura e remove transação vinculada', () async {
      final month = DateTime(2026, 11, 1);

      await service.markInvoicePaid(
        cardId: 'card-1',
        cardName: 'Nubank',
        month: month,
        amount: 800,
        generateTransaction: true,
      );

      final transactionId = await service.getLinkedPaymentTransactionId(
        'card-1',
        month,
      );
      expect(transactionId, isNotNull);

      await service.unmarkInvoicePaid(
        cardId: 'card-1',
        month: month,
        deleteLinkedTransaction: true,
      );

      expect(await cardsRepo.isInvoicePaid('card-1', month), isFalse);

      final paymentTx = await (db.select(db.transactions)
            ..where((t) => t.id.equals(transactionId!)))
          .getSingleOrNull();
      expect(paymentTx, isNull);

      final linkedId = await service.getLinkedPaymentTransactionId(
        'card-1',
        month,
      );
      expect(linkedId, isNull);

      verify(() => syncService.tombstone('transaction', transactionId!))
          .called(1);
      verify(() => syncService.tombstone('app_setting', any())).called(2);
    });

    test('mantém transação quando deleteLinkedTransaction é false', () async {
      final month = DateTime(2026, 11, 1);

      await service.markInvoicePaid(
        cardId: 'card-1',
        cardName: 'Nubank',
        month: month,
        amount: 800,
        generateTransaction: true,
      );

      final transactionId = await service.getLinkedPaymentTransactionId(
        'card-1',
        month,
      );

      await service.unmarkInvoicePaid(
        cardId: 'card-1',
        month: month,
        deleteLinkedTransaction: false,
      );

      expect(await cardsRepo.isInvoicePaid('card-1', month), isFalse);

      final paymentTx = await (db.select(db.transactions)
            ..where((t) => t.id.equals(transactionId!)))
          .getSingleOrNull();
      expect(paymentTx, isNotNull);
    });
  });
}
