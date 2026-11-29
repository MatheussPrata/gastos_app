import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:gastos_app/core/database/app_database.dart';
import 'package:gastos_app/core/sync/sync_service.dart';
import 'package:gastos_app/features/tags/repository/tags_repository.dart';

class _MockSyncService extends Mock implements SyncService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _MockSyncService syncService;
  late TagsRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    syncService = _MockSyncService();
    when(() => syncService.currentUserId()).thenAnswer((_) async => 'user-1');
    when(() => syncService.push()).thenAnswer((_) async => const SyncOutcome());
    when(() => syncService.tombstone(any(), any())).thenAnswer((_) async {});
    when(() => syncService.clearTombstone(any(), any()))
        .thenAnswer((_) async {});

    repo = TagsRepository(database: db, syncService: syncService);
  });

  tearDown(() async {
    await db.close();
  });

  group('TagsRepository - CRUD', () {
    test('cria, lista, edita, arquiva e desarquiva', () async {
      final created = await repo.createTag(
        id: 'tag-1',
        userId: 'user-1',
        name: 'Viagem Europa',
        color: 0xFF2D9CDB,
        icon: 'flight',
        kind: 'trip',
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 20),
      );

      expect(created.id, 'tag-1');
      expect(created.name, 'Viagem Europa');
      expect(created.kind, 'trip');
      expect(created.isArchived, isFalse);
      expect(created.isSynced, isFalse);
      verify(() => syncService.clearTombstone('tag', 'tag-1')).called(1);

      var active = await repo.getTags();
      expect(active, hasLength(1));
      expect(active.single.name, 'Viagem Europa');

      final updated = await repo.updateTag(
        created.copyWith(name: 'Viagem Europa 2027'),
      );
      expect(updated.name, 'Viagem Europa 2027');
      expect(updated.isSynced, isFalse);
      expect((await repo.getTagById('tag-1'))!.name, 'Viagem Europa 2027');

      await repo.setArchived('tag-1', archived: true);
      expect(await repo.getTags(), isEmpty);
      final all = await repo.getTags(includeArchived: true);
      expect(all, hasLength(1));
      expect(all.single.isArchived, isTrue);
      expect((await repo.getTagById('tag-1'))!.isArchived, isTrue);

      await repo.setArchived('tag-1', archived: false);
      active = await repo.getTags();
      expect(active, hasLength(1));
      expect(active.single.isArchived, isFalse);

      verify(() => syncService.push()).called(4);
    });
  });

  group('TagsRepository - deleteTag', () {
    test('remove a tag, limpa tagId das transações e grava tombstone',
        () async {
      await repo.createTag(id: 'tag-1', userId: 'user-1', name: 'Trabalho');
      await repo.createTag(id: 'tag-2', userId: 'user-1', name: 'Pessoal');

      await _insertTransaction(
        db,
        id: 'tx-1',
        tagId: 'tag-1',
        date: DateTime(2026, 11, 10),
      );
      await _insertTransaction(
        db,
        id: 'tx-2',
        tagId: 'tag-1',
        date: DateTime(2026, 11, 12),
      );
      await _insertTransaction(
        db,
        id: 'tx-3',
        tagId: 'tag-2',
        date: DateTime(2026, 11, 13),
      );
      await _insertTransaction(
        db,
        id: 'tx-4',
        date: DateTime(2026, 11, 14),
      );

      await repo.deleteTag('tag-1');

      expect(await repo.getTagById('tag-1'), isNull);
      verify(() => syncService.tombstone('tag', 'tag-1')).called(1);

      final transactions = await db.select(db.transactions).get();
      final byId = {for (final t in transactions) t.id: t};

      expect(byId['tx-1']!.tagId, isNull);
      expect(byId['tx-2']!.tagId, isNull);
      expect(byId['tx-1']!.isSynced, isFalse);
      expect(byId['tx-2']!.isSynced, isFalse);
      expect(byId['tx-2']!.updatedAt.isAfter(DateTime(2026, 11, 12)), isTrue);

      expect(byId['tx-3']!.tagId, 'tag-2');
      expect(byId['tx-4']!.tagId, isNull);
    });
  });

  group('TagsRepository - getTagSummaries', () {
    test('agrega despesas, receitas, saldo, contagem, top categoria e data',
        () async {
      await db.into(db.categories).insert(CategoriesCompanion.insert(
            id: 'cat-market',
            name: 'Mercado',
            color: 0xFF43AA8B,
            icon: 'shopping_basket',
          ));
      await db.into(db.categories).insert(CategoriesCompanion.insert(
            id: 'cat-transport',
            name: 'Transporte',
            color: 0xFFF9C74F,
            icon: 'directions_bus',
          ));

      await repo.createTag(id: 'tag-1', userId: 'user-1', name: 'Casa');
      await repo.createTag(id: 'tag-2', userId: 'user-1', name: 'Sem gastos');
      await repo.createTag(id: 'tag-3', userId: 'user-1', name: 'Arquivada');
      await repo.setArchived('tag-3', archived: true);

      await _insertTransaction(
        db,
        id: 'tx-1',
        tagId: 'tag-1',
        date: DateTime(2026, 11, 5),
        amount: 100,
        categoryId: 'cat-market',
      );
      await _insertTransaction(
        db,
        id: 'tx-2',
        tagId: 'tag-1',
        date: DateTime(2026, 11, 20),
        amount: 50,
        categoryId: 'cat-market',
      );
      await _insertTransaction(
        db,
        id: 'tx-3',
        tagId: 'tag-1',
        date: DateTime(2026, 11, 18),
        amount: 20,
        categoryId: 'cat-transport',
      );
      await _insertTransaction(
        db,
        id: 'tx-4',
        tagId: 'tag-1',
        date: DateTime(2026, 11, 15),
        amount: 300,
        isExpense: false,
      );
      await _insertTransaction(
        db,
        id: 'tx-5',
        tagId: 'tag-3',
        date: DateTime(2026, 11, 21),
        amount: 999,
        categoryId: 'cat-market',
      );

      final summaries = await repo.getTagSummaries();
      expect(summaries, hasLength(2));

      final casa = summaries.firstWhere((s) => s.tag.id == 'tag-1');
      expect(casa.totalExpenses, 170);
      expect(casa.totalIncome, 300);
      expect(casa.balance, 130);
      expect(casa.transactionCount, 4);
      expect(casa.topCategoryName, 'Mercado');
      expect(casa.lastTransactionDate, DateTime(2026, 11, 20));

      final empty = summaries.firstWhere((s) => s.tag.id == 'tag-2');
      expect(empty.totalExpenses, 0);
      expect(empty.totalIncome, 0);
      expect(empty.balance, 0);
      expect(empty.transactionCount, 0);
      expect(empty.topCategoryName, isNull);
      expect(empty.lastTransactionDate, isNull);

      final withArchived = await repo.getTagSummaries(includeArchived: true);
      expect(withArchived, hasLength(3));
      final archived = withArchived.firstWhere((s) => s.tag.id == 'tag-3');
      expect(archived.totalExpenses, 999);
      expect(archived.transactionCount, 1);
    });
  });
}

Future<void> _insertTransaction(
  AppDatabase db, {
  required String id,
  required DateTime date,
  String? tagId,
  double amount = 10,
  String? categoryId,
  bool isExpense = true,
}) async {
  await db.into(db.transactions).insert(TransactionsCompanion.insert(
        id: id,
        userId: 'user-1',
        amount: amount,
        description: 'tx-$id',
        date: date,
        categoryId: Value(categoryId),
        tagId: Value(tagId),
        isExpense: Value(isExpense),
        createdAt: date,
        updatedAt: date,
      ));
}
