import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_app/core/database/app_database.dart' as db;
import 'package:gastos_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:gastos_app/features/capture_notifications/repository/captured_transactions_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late db.AppDatabase database;
  late CapturedTransactionsRepository repo;

  setUp(() {
    database = db.AppDatabase.forTesting(NativeDatabase.memory());
    repo = CapturedTransactionsRepository(database: database);
  });

  tearDown(() async {
    await database.close();
  });

  CapturedTransaction _sample({
    required String id,
    required String fingerprint,
    double amount = 10.0,
  }) {
    return CapturedTransaction(
      id: id,
      source: 'notification',
      packageName: 'com.nu.production',
      bankName: 'Nubank',
      amount: amount,
      description: 'Padaria Central',
      isExpense: true,
      paymentMethod: 'Cartão de Crédito',
      capturedAt: DateTime(2026, 11, 29),
      transactionDate: DateTime(2026, 11, 29),
      rawTitle: 'Compra aprovada',
      rawText: 'Compra de R\$ $amount',
      fingerprint: fingerprint,
    );
  }

  test('insere rascunho novo', () async {
    final inserted = await repo.insertIfNew(_sample(
      id: 'c1',
      fingerprint: 'fp1',
    ));
    expect(inserted, isNotNull);

    final pending = await repo.listPending();
    expect(pending.length, 1);
    expect(pending.first.id, 'c1');
  });

  test('deduplica por fingerprint', () async {
    final first = await repo.insertIfNew(_sample(
      id: 'c1',
      fingerprint: 'fp-dup',
    ));
    expect(first, isNotNull);

    final second = await repo.insertIfNew(_sample(
      id: 'c2',
      fingerprint: 'fp-dup',
    ));
    expect(second, isNull);

    final pending = await repo.listPending();
    expect(pending.length, 1);
  });

  test('lista apenas pendentes', () async {
    await repo.insertIfNew(_sample(id: 'c1', fingerprint: 'fp1'));
    final discarded = await repo.insertIfNew(_sample(
      id: 'c2',
      fingerprint: 'fp2',
    ));
    expect(discarded, isNotNull);
    await repo.markDiscarded('c2');

    final pending = await repo.listPending();
    expect(pending.length, 1);
    expect(pending.first.id, 'c1');
  });

  test('marca como confirmado', () async {
    await repo.insertIfNew(_sample(id: 'c1', fingerprint: 'fp1'));
    await repo.markConfirmed('c1');

    final pending = await repo.listPending();
    expect(pending, isEmpty);

    final confirmed = await repo.getById('c1');
    expect(confirmed, isNotNull);
    expect(confirmed!.status, 'confirmed');
  });

  test('marca como descartado e limpa', () async {
    await repo.insertIfNew(_sample(id: 'c1', fingerprint: 'fp1'));
    await repo.markDiscarded('c1');

    var pending = await repo.listPending();
    expect(pending, isEmpty);

    final cleared = await repo.clearDiscarded();
    expect(cleared, 1);

    final all = await database.select(database.pendingCapturedTransactions).get();
    expect(all, isEmpty);
  });

  test('watchPending emite atualizações', () async {
    await repo.insertIfNew(_sample(id: 'c1', fingerprint: 'fp1'));

    final stream = repo.watchPending();
    expectLater(
      stream,
      emitsInOrder([
        hasLength(1),
        hasLength(0),
      ]),
    );

    await repo.markDiscarded('c1');
  });

  test('watchPendingCount emite contagem', () async {
    await repo.insertIfNew(_sample(id: 'c1', fingerprint: 'fp1'));
    await repo.insertIfNew(_sample(id: 'c2', fingerprint: 'fp2'));

    final stream = repo.watchPendingCount();
    expectLater(
      stream,
      emitsInOrder([
        2,
        1,
      ]),
    );

    await repo.markConfirmed('c1');
  });
}
