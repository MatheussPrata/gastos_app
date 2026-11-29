import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart' as db;
import '../models/receipt_price_analytics.dart';
import 'receipt_product_name_normalizer.dart';

/// Serviço puro e testável que constrói análises de histórico de preços e
/// inflação pessoal a partir dos cupons fiscais armazenados.
class ReceiptPriceAnalyticsService {
  /// Cria o serviço com o banco e um normalizador opcional.
  ReceiptPriceAnalyticsService({
    required db.AppDatabase database,
    ReceiptProductNameNormalizer? normalizer,
  })  : _database = database,
        _normalizer = normalizer ?? const ReceiptProductNameNormalizer();

  final db.AppDatabase _database;
  final ReceiptProductNameNormalizer _normalizer;

  static const int _topLimit = 20;

  /// Constrói a análise completa de preços, respeitando o filtro de data
  /// [since] e o número mínimo de ocorrências [minOccurrencesForHistory].
  Future<ReceiptPriceAnalytics> buildAnalytics({
    DateTime? since,
    int minOccurrencesForHistory = 2,
  }) async {
    final receipts = await _loadReceipts(since);
    final receiptIds = receipts.map((r) => r.id).toList();

    if (receiptIds.isEmpty) {
      return const ReceiptPriceAnalytics(
        totalReceiptsAnalyzed: 0,
        totalItemsAnalyzed: 0,
        personalInflationPercent: 0,
        productHistories: [],
        topProductsBySpend: [],
        topProductsByFrequency: [],
        establishmentRankings: [],
      );
    }

    final items = await _loadItems(receiptIds);
    final receiptById = {for (final r in receipts) r.id: r};

    final productGroups = <String, _ProductAccumulator>{};
    final establishmentGroups = <String, _EstablishmentAccumulator>{};
    var totalItemsAnalyzed = 0;

    for (final item in items) {
      final receipt = receiptById[item.receiptId];
      if (receipt == null) continue;

      final totalPrice = item.totalPrice;
      if (totalPrice <= 0) continue;

      final unitPrice = _effectiveUnitPrice(item);
      if (unitPrice <= 0) continue;

      final normalizedKey = _normalizer.normalize(item.name);
      if (normalizedKey.isEmpty) continue;

      totalItemsAnalyzed++;

      final displayName = _normalizer.displayName(item.name);
      final group = productGroups.putIfAbsent(
        normalizedKey,
        () => _ProductAccumulator(
          normalizedKey: normalizedKey,
          displayName: displayName,
        ),
      );
      group.add(
        ProductPricePoint(
          date: receipt.issueDate,
          unitPrice: unitPrice,
          quantity: item.quantity,
          totalPrice: totalPrice,
          establishmentName: receipt.establishmentName,
          establishmentCnpj: receipt.establishmentCnpj,
          receiptId: receipt.id,
        ),
        displayName,
      );
    }

    for (final receipt in receipts) {
      final key = _establishmentKey(receipt);
      final name = receipt.establishmentName.trim();
      final group = establishmentGroups.putIfAbsent(
        key,
        () => _EstablishmentAccumulator(
          key: key,
          name: name,
          cnpj: receipt.establishmentCnpj,
        ),
      );
      group.addVisit(receipt.totalAmount);
    }

    final productHistories = _buildProductHistories(
      productGroups,
      minOccurrencesForHistory,
    );
    final rankings = _buildRankings(productGroups);

    return ReceiptPriceAnalytics(
      totalReceiptsAnalyzed: receipts.length,
      totalItemsAnalyzed: totalItemsAnalyzed,
      personalInflationPercent: _calculatePersonalInflation(productHistories),
      productHistories: productHistories,
      topProductsBySpend: rankings.topBySpend,
      topProductsByFrequency: rankings.topByFrequency,
      establishmentRankings: _buildEstablishmentRankings(establishmentGroups),
    );
  }

  Future<List<db.Receipt>> _loadReceipts(DateTime? since) async {
    final query = _database.select(_database.receipts)
      ..orderBy([(r) => OrderingTerm.asc(r.issueDate)]);

    if (since != null) {
      query.where((r) => r.issueDate.isBiggerOrEqualValue(since));
    }

    return query.get();
  }

  Future<List<db.ReceiptItem>> _loadItems(List<String> receiptIds) async {
    if (receiptIds.isEmpty) return const [];

    return (_database.select(_database.receiptItems)
          ..where((i) => i.receiptId.isIn(receiptIds))
          ..orderBy([(i) => OrderingTerm.asc(i.receiptId)]))
        .get();
  }

  double _effectiveUnitPrice(db.ReceiptItem item) {
    if (item.unitPrice > 0) return item.unitPrice;
    if (item.quantity > 0 && item.totalPrice > 0) {
      return item.totalPrice / item.quantity;
    }
    return 0;
  }

  String _establishmentKey(db.Receipt receipt) {
    final cnpj = receipt.establishmentCnpj.replaceAll(RegExp('[^0-9]'), '');
    if (cnpj.length >= 8) return cnpj;

    return _normalizer.normalize(receipt.establishmentName);
  }

  List<ProductPriceHistory> _buildProductHistories(
    Map<String, _ProductAccumulator> groups,
    int minOccurrences,
  ) {
    final histories = <ProductPriceHistory>[];

    for (final group in groups.values) {
      if (group.points.length < minOccurrences) continue;

      final sortedPoints = List<ProductPricePoint>.from(group.points)
        ..sort((a, b) => a.date.compareTo(b.date));

      final firstPrice = sortedPoints.first.unitPrice;
      final latestPrice = sortedPoints.last.unitPrice;
      final priceVariation = firstPrice > 0
          ? ((latestPrice - firstPrice) / firstPrice) * 100
          : 0.0;

      var totalQuantity = 0.0;
      var totalSpent = 0.0;
      var minPrice = double.infinity;
      var maxPrice = 0.0;
      ProductPricePoint? cheapestPoint;

      for (final point in sortedPoints) {
        totalQuantity += point.quantity;
        totalSpent += point.totalPrice;
        if (point.unitPrice < minPrice) minPrice = point.unitPrice;
        if (point.unitPrice > maxPrice) maxPrice = point.unitPrice;

        final isCheaper = cheapestPoint == null ||
            point.unitPrice < cheapestPoint.unitPrice ||
            (point.unitPrice == cheapestPoint.unitPrice &&
                point.date.isAfter(cheapestPoint.date));
        if (isCheaper) {
          cheapestPoint = point;
        }
      }

      final averagePrice = totalQuantity > 0 ? totalSpent / totalQuantity : 0.0;

      histories.add(
        ProductPriceHistory(
          normalizedKey: group.normalizedKey,
          displayName: group.displayName,
          points: sortedPoints,
          averagePrice: averagePrice,
          minPrice: minPrice == double.infinity ? 0.0 : minPrice,
          maxPrice: maxPrice,
          latestPrice: latestPrice,
          firstPrice: firstPrice,
          priceVariationPercent: priceVariation,
          cheapestPoint: cheapestPoint!,
          totalSpent: totalSpent,
          purchaseCount: sortedPoints.length,
        ),
      );
    }

    return histories..sort((a, b) => b.totalSpent.compareTo(a.totalSpent));
  }

  ({List<ProductSpendRanking> topBySpend, List<ProductSpendRanking> topByFrequency})
      _buildRankings(Map<String, _ProductAccumulator> groups) {
    final allRankings = groups.values.map((group) {
      var totalSpent = 0.0;
      var totalQuantity = 0.0;
      for (final point in group.points) {
        totalSpent += point.totalPrice;
        totalQuantity += point.quantity;
      }
      final averageUnitPrice = totalQuantity > 0 ? totalSpent / totalQuantity : 0.0;

      return ProductSpendRanking(
        normalizedKey: group.normalizedKey,
        displayName: group.displayName,
        totalSpent: totalSpent,
        purchaseCount: group.points.length,
        averageUnitPrice: averageUnitPrice,
      );
    }).toList();

    final bySpend = List<ProductSpendRanking>.from(allRankings)
      ..sort((a, b) => b.totalSpent.compareTo(a.totalSpent));
    final byFrequency = List<ProductSpendRanking>.from(allRankings)
      ..sort((a, b) => b.purchaseCount.compareTo(a.purchaseCount));

    return (
      topBySpend: bySpend.take(_topLimit).toList(),
      topByFrequency: byFrequency.take(_topLimit).toList(),
    );
  }

  double _calculatePersonalInflation(List<ProductPriceHistory> histories) {
    if (histories.isEmpty) return 0;

    var weightedSum = 0.0;
    var totalWeight = 0.0;
    var simpleSum = 0.0;

    for (final history in histories) {
      final variation = history.priceVariationPercent;
      final weight = history.totalSpent;

      simpleSum += variation;
      if (weight > 0) {
        weightedSum += variation * weight;
        totalWeight += weight;
      }
    }

    if (totalWeight > 0) return weightedSum / totalWeight;
    return simpleSum / histories.length;
  }

  List<EstablishmentRanking> _buildEstablishmentRankings(
    Map<String, _EstablishmentAccumulator> groups,
  ) {
    final rankings = groups.values.map((group) {
      return EstablishmentRanking(
        establishmentKey: group.key,
        establishmentName: group.name,
        establishmentCnpj: group.cnpj,
        totalSpent: group.totalSpent,
        visitCount: group.visitCount,
        averageTicket: group.visitCount > 0 ? group.totalSpent / group.visitCount : 0.0,
      );
    }).toList();

    rankings.sort((a, b) => b.totalSpent.compareTo(a.totalSpent));
    return rankings;
  }
}

class _ProductAccumulator {
  _ProductAccumulator({
    required this.normalizedKey,
    required String displayName,
  }) : _displayNameCounts = {displayName: 1};

  final String normalizedKey;
  final Map<String, int> _displayNameCounts;
  final List<ProductPricePoint> points = [];

  String get displayName {
    var best = normalizedKey;
    var bestCount = -1;
    for (final entry in _displayNameCounts.entries) {
      if (entry.value > bestCount) {
        bestCount = entry.value;
        best = entry.key;
      }
    }
    return best;
  }

  void add(ProductPricePoint point, String displayName) {
    points.add(point);
    _displayNameCounts[displayName] =
        (_displayNameCounts[displayName] ?? 0) + 1;
  }
}

class _EstablishmentAccumulator {
  _EstablishmentAccumulator({
    required this.key,
    required this.name,
    required this.cnpj,
  });

  final String key;
  String name;
  final String cnpj;
  double totalSpent = 0;
  int visitCount = 0;

  void addVisit(double amount) {
    totalSpent += amount;
    visitCount++;
  }
}
