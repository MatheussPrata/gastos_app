import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/sync/sync_service.dart';
import 'package:kuanto_app/features/categories/models/category_models.dart' as cat;
import 'package:kuanto_app/features/imports/models/import_models.dart';
import 'package:kuanto_app/features/imports/services/statement_import_service.dart';
import 'package:kuanto_app/features/transactions/repository/transactions_repository.dart';
import 'package:uuid/uuid.dart';

class _FakeStorage extends Mock implements FlutterSecureStorage {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late db.AppDatabase database;
  late TransactionsRepository repository;
  late ProviderContainer container;
  late StatementImportService service;

  setUp(() {
    database = db.AppDatabase.forTesting(NativeDatabase.memory());
    final storage = _FakeStorage();
    when(() => storage.read(key: any(named: 'key')))
        .thenAnswer((_) async => 'true');
    repository = TransactionsRepository(
      database: database,
      uuid: const Uuid(),
      syncService: SyncService(database: database, storage: storage),
    );
    container = ProviderContainer(
      overrides: [
        transactionsRepositoryProvider.overrideWithValue(repository),
      ],
    );
    service = container.read(statementImportServiceProvider);
  });

  tearDown(() async {
    container.dispose();
    await database.close();
  });

  Future<void> seedCategory() async {
    await database.into(database.categories).insert(
          db.CategoriesCompanion.insert(
            id: 'cat-moradia',
            name: 'Moradia',
            color: 0xFF0000,
            icon: 'home',
          ),
        );
  }

  group('StatementImportService', () {
    test('importa "Cama 4/12" e cria 12 parcelas com datas corretas', () async {
      await seedCategory();

      final result = StatementImportResult(
        fileName: 'fatura.csv',
        fileType: 'csv',
        transactions: [
          ImportedTransaction(
            id: 'i1',
            date: _date,
            amount: 1200.0,
            rawDescription: 'Cama 4/12',
            description: 'Cama',
            currentInstallment: 4,
            totalInstallments: 12,
            expandInstallments: true,
            selectedCategoryId: 'cat-moradia',
          ),
        ],
      );

      final persisted = await service.persist(
        result,
        userId: 'u1',
        defaultPaymentMethod: 'Cartão de Crédito',
      );

      expect(persisted, 12);

      final all = await database.select(database.transactions).get();
      expect(all.length, 12);

      final groupIds = all.map((t) => t.installmentGroupId).toSet();
      expect(groupIds.length, 1);
      expect(groupIds.first, isNotNull);

      all.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));

      for (var i = 0; i < 12; i++) {
        final tx = all[i];
        expect(tx.installmentNumber, i + 1);
        expect(tx.description, 'Cama');
        expect(tx.amount, closeTo(100.0, 0.01));
        expect(tx.isInstallment, isTrue);
        expect(tx.totalInstallments, 12);
        expect(tx.paymentMethod, 'Cartão de Crédito');
        expect(tx.categoryId, 'cat-moradia');

        final expectedDate = DateTime(2026, 7 + i, 10);
        expect(tx.date, expectedDate);

        if (i < 4) {
          expect(tx.isPaid, isTrue, reason: 'parcela ${i + 1} deve estar paga');
        } else {
          expect(tx.isPaid, isFalse,
              reason: 'parcela ${i + 1} deve ser futura');
        }
      }
    });

    test('reimportar "Cama 4/12" detecta duplicata e não cria novas', () async {
      await seedCategory();

      final first = StatementImportResult(
        fileName: 'fatura.csv',
        fileType: 'csv',
        transactions: [
          ImportedTransaction(
            id: 'i1',
            date: _date,
            amount: 1200.0,
            rawDescription: 'Cama 4/12',
            description: 'Cama',
            currentInstallment: 4,
            totalInstallments: 12,
            expandInstallments: true,
            selectedCategoryId: 'cat-moradia',
          ),
        ],
      );

      await service.persist(first, userId: 'u1');
      expect((await database.select(database.transactions).get()).length, 12);

      final existing = await repository.getTransactions();
      final enriched = await service.enrich(
        first,
        existingTransactions: existing,
        categories: [
          const cat.Category(
            id: 'cat-moradia',
            name: 'Moradia',
            color: 0xFF0000,
            icon: 'home',
          ),
        ],
      );

      expect(enriched.transactions.first.isDuplicate, isTrue);

      final persistedAgain = await service.persist(enriched, userId: 'u1');
      expect(persistedAgain, 0);
      expect((await database.select(database.transactions).get()).length, 12);
    });

    test('reimportar "Cama 5/12" também detecta duplicata', () async {
      await seedCategory();

      final first = StatementImportResult(
        fileName: 'fatura.csv',
        fileType: 'csv',
        transactions: [
          ImportedTransaction(
            id: 'i1',
            date: _date,
            amount: 1200.0,
            rawDescription: 'Cama 4/12',
            description: 'Cama',
            currentInstallment: 4,
            totalInstallments: 12,
            expandInstallments: true,
            selectedCategoryId: 'cat-moradia',
          ),
        ],
      );

      await service.persist(first, userId: 'u1');

      final nextMonth = StatementImportResult(
        fileName: 'fatura.csv',
        fileType: 'csv',
        transactions: [
          ImportedTransaction(
            id: 'i2',
            date: _dateNextMonth,
            amount: 1200.0,
            rawDescription: 'Cama 5/12',
            description: 'Cama',
            currentInstallment: 5,
            totalInstallments: 12,
            expandInstallments: true,
            selectedCategoryId: 'cat-moradia',
          ),
        ],
      );

      final existing = await repository.getTransactions();
      final enriched = await service.enrich(
        nextMonth,
        existingTransactions: existing,
        categories: [
          const cat.Category(
            id: 'cat-moradia',
            name: 'Moradia',
            color: 0xFF0000,
            icon: 'home',
          ),
        ],
      );

      expect(enriched.transactions.first.isDuplicate, isTrue);

      final persistedAgain = await service.persist(enriched, userId: 'u1');
      expect(persistedAgain, 0);
      expect((await database.select(database.transactions).get()).length, 12);
    });
  });
}

final _date = DateTime(2026, 10, 10);
final _dateNextMonth = DateTime(2026, 11, 10);
