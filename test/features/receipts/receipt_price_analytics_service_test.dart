import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/features/receipts/services/receipt_price_analytics_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late db.AppDatabase database;
  late ReceiptPriceAnalyticsService service;

  setUp(() {
    database = db.AppDatabase.forTesting(NativeDatabase.memory());
    service = ReceiptPriceAnalyticsService(database: database);
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> insertReceipt({
    required String id,
    required String establishmentName,
    required String establishmentCnpj,
    required DateTime issueDate,
    required double totalAmount,
    required List<Map<String, dynamic>> items,
  }) async {
    await database.into(database.receipts).insert(
          db.ReceiptsCompanion(
            id: Value(id),
            transactionId: Value('tx-$id'),
            establishmentName: Value(establishmentName),
            establishmentCnpj: Value(establishmentCnpj),
            issueDate: Value(issueDate),
            totalAmount: Value(totalAmount),
            createdAt: Value(issueDate),
          ),
        );

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      await database.into(database.receiptItems).insert(
            db.ReceiptItemsCompanion(
              id: Value('$id-item-$i'),
              receiptId: Value(id),
              name: Value(item['name'] as String),
              quantity: Value(item['quantity'] as double? ?? 1.0),
              unitPrice: Value(item['unitPrice'] as double? ?? 0.0),
              totalPrice: Value(item['totalPrice'] as double),
            ),
          );
    }
  }

  test('retorna analise vazia quando nao ha cupons', () async {
    final analytics = await service.buildAnalytics();

    expect(analytics.totalReceiptsAnalyzed, 0);
    expect(analytics.totalItemsAnalyzed, 0);
    expect(analytics.personalInflationPercent, 0.0);
    expect(analytics.productHistories, isEmpty);
    expect(analytics.topProductsBySpend, isEmpty);
    expect(analytics.topProductsByFrequency, isEmpty);
    expect(analytics.establishmentRankings, isEmpty);
  });

  test('agrupa itens pelo nome normalizado', () async {
    await insertReceipt(
      id: 'r1',
      establishmentName: 'Mercado A',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 6, 1),
      totalAmount: 20.0,
      items: [
        {'name': 'Coca-Cola 2L', 'unitPrice': 10.0, 'totalPrice': 10.0},
        {'name': 'COCA COLA 2 LT', 'unitPrice': 10.0, 'totalPrice': 10.0},
      ],
    );

    final analytics = await service.buildAnalytics();

    expect(analytics.totalReceiptsAnalyzed, 1);
    expect(analytics.totalItemsAnalyzed, 2);
    expect(analytics.productHistories.length, 1);

    final history = analytics.productHistories.first;
    expect(history.normalizedKey, 'coca cola 2l');
    expect(history.purchaseCount, 2);
    expect(history.totalSpent, 20.0);
  });

  test('calcula variacao percentual e inflacao pessoal ponderada', () async {
    await insertReceipt(
      id: 'r1',
      establishmentName: 'Mercado A',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 6, 1),
      totalAmount: 10.0,
      items: [
        {'name': 'Arroz 5kg', 'unitPrice': 10.0, 'totalPrice': 10.0},
      ],
    );
    await insertReceipt(
      id: 'r2',
      establishmentName: 'Mercado B',
      establishmentCnpj: '98.765.432/0001-10',
      issueDate: DateTime(2026, 7, 1),
      totalAmount: 20.0,
      items: [
        {'name': 'ARROZ 5 KG', 'unitPrice': 20.0, 'totalPrice': 20.0},
      ],
    );

    final analytics = await service.buildAnalytics();

    final history = analytics.productHistories.first;
    expect(history.firstPrice, 10.0);
    expect(history.latestPrice, 20.0);
    expect(history.priceVariationPercent, 100.0);
    expect(analytics.personalInflationPercent, 100.0);
  });

  test('inflacao pessoal e media ponderada entre produtos', () async {
    await insertReceipt(
      id: 'r1',
      establishmentName: 'Mercado A',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 6, 1),
      totalAmount: 30.0,
      items: [
        {'name': 'Arroz 5kg', 'unitPrice': 10.0, 'totalPrice': 10.0},
        {'name': 'Feijao 1kg', 'unitPrice': 20.0, 'totalPrice': 20.0},
      ],
    );
    await insertReceipt(
      id: 'r2',
      establishmentName: 'Mercado A',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 7, 1),
      totalAmount: 35.0,
      items: [
        {'name': 'Arroz 5kg', 'unitPrice': 12.0, 'totalPrice': 12.0},
        {'name': 'Feijao 1kg', 'unitPrice': 23.0, 'totalPrice': 23.0},
      ],
    );

    final analytics = await service.buildAnalytics();

    // Arroz: +20%, Feijao: +15%. Ponderado por total gasto:
    // Arroz gastou 22, Feijao gastou 43. Total 65.
    // (20*22 + 15*43) / 65 = (440 + 645) / 65 = 1085 / 65 = 16.69
    expect(analytics.personalInflationPercent, closeTo(16.69, 0.01));
  });

  test('identifica ponto de compra mais barato com desempate por data', () async {
    await insertReceipt(
      id: 'r1',
      establishmentName: 'Mercado Caro',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 6, 1),
      totalAmount: 12.0,
      items: [
        {'name': 'Leite', 'unitPrice': 12.0, 'totalPrice': 12.0},
      ],
    );
    await insertReceipt(
      id: 'r2',
      establishmentName: 'Mercado Barato',
      establishmentCnpj: '98.765.432/0001-10',
      issueDate: DateTime(2026, 7, 1),
      totalAmount: 10.0,
      items: [
        {'name': 'Leite', 'unitPrice': 10.0, 'totalPrice': 10.0},
      ],
    );
    await insertReceipt(
      id: 'r3',
      establishmentName: 'Mercado Barato Novo',
      establishmentCnpj: '11.111.111/0001-11',
      issueDate: DateTime(2026, 8, 1),
      totalAmount: 10.0,
      items: [
        {'name': 'Leite', 'unitPrice': 10.0, 'totalPrice': 10.0},
      ],
    );

    final analytics = await service.buildAnalytics();

    final history = analytics.productHistories.first;
    expect(history.cheapestPoint.establishmentName, 'Mercado Barato Novo');
    expect(history.cheapestPoint.unitPrice, 10.0);
  });

  test('ranking de produtos por gasto e frequencia', () async {
    await insertReceipt(
      id: 'r1',
      establishmentName: 'Mercado A',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 6, 1),
      totalAmount: 30.0,
      items: [
        {'name': 'Arroz', 'unitPrice': 10.0, 'totalPrice': 10.0},
        {'name': 'Feijao', 'unitPrice': 20.0, 'totalPrice': 20.0},
      ],
    );
    await insertReceipt(
      id: 'r2',
      establishmentName: 'Mercado A',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 7, 1),
      totalAmount: 15.0,
      items: [
        {'name': 'Arroz', 'unitPrice': 15.0, 'totalPrice': 15.0},
      ],
    );

    final analytics = await service.buildAnalytics();

    expect(analytics.topProductsBySpend.first.normalizedKey, 'arroz');
    expect(analytics.topProductsBySpend.first.totalSpent, 25.0);
    expect(analytics.topProductsByFrequency.first.normalizedKey, 'arroz');
    expect(analytics.topProductsByFrequency.first.purchaseCount, 2);
  });

  test('ranking de estabelecimentos agrupa por CNPJ', () async {
    await insertReceipt(
      id: 'r1',
      establishmentName: 'Supermercado X Filial 1',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 6, 1),
      totalAmount: 100.0,
      items: [
        {'name': 'Item', 'unitPrice': 100.0, 'totalPrice': 100.0},
      ],
    );
    await insertReceipt(
      id: 'r2',
      establishmentName: 'Supermercado X Filial 2',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 7, 1),
      totalAmount: 50.0,
      items: [
        {'name': 'Item', 'unitPrice': 50.0, 'totalPrice': 50.0},
      ],
    );
    await insertReceipt(
      id: 'r3',
      establishmentName: 'Mercado Y',
      establishmentCnpj: '98.765.432/0001-10',
      issueDate: DateTime(2026, 7, 1),
      totalAmount: 30.0,
      items: [
        {'name': 'Item', 'unitPrice': 30.0, 'totalPrice': 30.0},
      ],
    );

    final analytics = await service.buildAnalytics();

    expect(analytics.establishmentRankings.length, 2);
    final first = analytics.establishmentRankings.first;
    expect(first.establishmentKey, '12345678000190');
    expect(first.totalSpent, 150.0);
    expect(first.visitCount, 2);
    expect(first.averageTicket, 75.0);
  });

  test('filtro de periodo respeita since', () async {
    await insertReceipt(
      id: 'r1',
      establishmentName: 'Mercado Antigo',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 1, 1),
      totalAmount: 10.0,
      items: [
        {'name': 'Arroz', 'unitPrice': 10.0, 'totalPrice': 10.0},
      ],
    );
    await insertReceipt(
      id: 'r2',
      establishmentName: 'Mercado Recente',
      establishmentCnpj: '98.765.432/0001-10',
      issueDate: DateTime(2026, 7, 1),
      totalAmount: 12.0,
      items: [
        {'name': 'Arroz', 'unitPrice': 12.0, 'totalPrice': 12.0},
      ],
    );

    final analytics = await service.buildAnalytics(
      since: DateTime(2026, 6, 1),
    );

    expect(analytics.totalReceiptsAnalyzed, 1);
    expect(analytics.productHistories, isEmpty);
    expect(analytics.topProductsBySpend.first.totalSpent, 12.0);
  });

  test('ignora itens com preco menor ou igual a zero', () async {
    await insertReceipt(
      id: 'r1',
      establishmentName: 'Mercado A',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 6, 1),
      totalAmount: 10.0,
      items: [
        {'name': 'Item Gratis', 'unitPrice': 0.0, 'totalPrice': 0.0},
        {'name': 'Item Pago', 'unitPrice': 10.0, 'totalPrice': 10.0},
      ],
    );

    final analytics = await service.buildAnalytics();

    expect(analytics.totalItemsAnalyzed, 1);
    expect(analytics.topProductsBySpend.first.normalizedKey, 'item pago');
  });

  test('preço unitario efetivo calculado por total / quantidade', () async {
    await insertReceipt(
      id: 'r1',
      establishmentName: 'Mercado A',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 6, 1),
      totalAmount: 20.0,
      items: [
        {
          'name': 'Macarrao',
          'quantity': 2.0,
          'unitPrice': 0.0,
          'totalPrice': 20.0,
        },
      ],
    );
    await insertReceipt(
      id: 'r2',
      establishmentName: 'Mercado A',
      establishmentCnpj: '12.345.678/0001-90',
      issueDate: DateTime(2026, 7, 1),
      totalAmount: 30.0,
      items: [
        {
          'name': 'Macarrao',
          'quantity': 2.0,
          'unitPrice': 0.0,
          'totalPrice': 30.0,
        },
      ],
    );

    final analytics = await service.buildAnalytics();

    final history = analytics.productHistories.first;
    expect(history.firstPrice, 10.0);
    expect(history.latestPrice, 15.0);
    expect(history.priceVariationPercent, 50.0);
  });
}
