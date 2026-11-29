import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:gastos_app/core/database/app_database.dart';
import 'package:gastos_app/core/sync/sync_service.dart';
import 'package:gastos_app/features/credit_cards/models/credit_card_model.dart';
import 'package:gastos_app/features/credit_cards/repository/credit_cards_repository.dart';
import 'package:gastos_app/features/credit_cards/services/credit_card_installment_advance_service.dart';
import 'package:gastos_app/features/credit_cards/utils/credit_card_cycle_helper.dart';

class _MockSyncService extends Mock implements SyncService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _MockSyncService syncService;
  late CreditCardsRepository cardsRepo;
  late CreditCardInstallmentAdvanceService service;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    syncService = _MockSyncService();
    when(() => syncService.push()).thenAnswer((_) async => const SyncOutcome());
    when(() => syncService.tombstone(any(), any())).thenAnswer((_) async {});
    when(() => syncService.clearTombstone(any(), any()))
        .thenAnswer((_) async {});

    cardsRepo = CreditCardsRepository(database: db, syncService: syncService);
    service = CreditCardInstallmentAdvanceService(
      database: db,
      syncService: syncService,
    );
  });

  tearDown(() async => db.close());

  group('getAdvanceableInstallments', () {
    setUp(() async {
      await cardsRepo.createCreditCard(const CreditCardItem(
        id: 'card-1',
        name: 'Nubank',
        color: 0xFF8A05BE,
        closingDay: 25,
        dueDay: 5,
      ));
    });

    test('retorna apenas parcelas futuras após o mês de referência', () async {
      const groupId = 'group-1';
      final baseDate = DateTime(2026, 11, 26); // fatura de dezembro

      // Parcela 1 -> dez/2026
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-p1',
        userId: 'u1',
        amount: 100,
        description: 'TV',
        date: baseDate,
        creditCardId: const Value('card-1'),
        isInstallment: const Value(true),
        installmentNumber: const Value(1),
        totalInstallments: const Value(3),
        installmentGroupId: const Value(groupId),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      // Parcela 2 -> jan/2027
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-p2',
        userId: 'u1',
        amount: 100,
        description: 'TV',
        date: DateTime(2026, 12, 26),
        creditCardId: const Value('card-1'),
        isInstallment: const Value(true),
        installmentNumber: const Value(2),
        totalInstallments: const Value(3),
        installmentGroupId: const Value(groupId),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      // Parcela 3 -> fev/2027
      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-p3',
        userId: 'u1',
        amount: 100,
        description: 'TV',
        date: DateTime(2027, 1, 26),
        creditCardId: const Value('card-1'),
        isInstallment: const Value(true),
        installmentNumber: const Value(3),
        totalInstallments: const Value(3),
        installmentGroupId: const Value(groupId),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      final future = await service.getAdvanceableInstallments(
        groupId,
        targetInvoiceMonth: DateTime(2026, 12, 1),
        closingDay: 25,
      );

      expect(future.length, equals(2));
      expect(future.map((t) => t.installmentNumber).toList(), equals([2, 3]));
    });
  });

  group('advanceInstallments', () {
    setUp(() async {
      await cardsRepo.createCreditCard(const CreditCardItem(
        id: 'card-1',
        name: 'Nubank',
        color: 0xFF8A05BE,
        closingDay: 25,
        dueDay: 5,
      ));
    });

    test('move parcelas futuras para o ciclo de targetInvoiceMonth', () async {
      const groupId = 'group-1';

      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-p1',
        userId: 'u1',
        amount: 100,
        description: 'TV',
        date: DateTime(2026, 11, 26),
        creditCardId: const Value('card-1'),
        isInstallment: const Value(true),
        installmentNumber: const Value(1),
        totalInstallments: const Value(3),
        installmentGroupId: const Value(groupId),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-p2',
        userId: 'u1',
        amount: 100,
        description: 'TV',
        date: DateTime(2026, 12, 26),
        creditCardId: const Value('card-1'),
        isInstallment: const Value(true),
        installmentNumber: const Value(2),
        totalInstallments: const Value(3),
        installmentGroupId: const Value(groupId),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: 'tx-p3',
        userId: 'u1',
        amount: 100,
        description: 'TV',
        date: DateTime(2027, 1, 26),
        creditCardId: const Value('card-1'),
        isInstallment: const Value(true),
        installmentNumber: const Value(3),
        totalInstallments: const Value(3),
        installmentGroupId: const Value(groupId),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));

      final result = await service.advanceInstallments(
        installmentGroupId: groupId,
        count: 2,
        targetInvoiceMonth: DateTime(2026, 12, 1),
        closingDay: 25,
      );

      expect(result.advancedCount, equals(2));
      expect(result.totalAdvancedAmount, equals(200));
      expect(result.updatedTransactionIds, containsAll(['tx-p2', 'tx-p3']));

      final updatedP2 = await (db.select(db.transactions)
            ..where((t) => t.id.equals('tx-p2')))
          .getSingle();
      final updatedP3 = await (db.select(db.transactions)
            ..where((t) => t.id.equals('tx-p3')))
          .getSingle();

      expect(
        CreditCardCycleHelper.invoiceMonthForDate(updatedP2.date, 25),
        equals(DateTime(2026, 12, 1)),
      );
      expect(
        CreditCardCycleHelper.invoiceMonthForDate(updatedP3.date, 25),
        equals(DateTime(2026, 12, 1)),
      );
      expect(updatedP2.installmentNumber, equals(2));
      expect(updatedP3.installmentNumber, equals(3));
      expect(updatedP2.creditCardId, equals('card-1'));
      expect(updatedP3.creditCardId, equals('card-1'));
      expect(updatedP2.isSynced, isFalse);
      expect(updatedP3.isSynced, isFalse);

      verify(() => syncService.push()).called(2);
    });
  });
}
