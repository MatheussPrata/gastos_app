import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

/// Ponto de preço de um produto em uma compra específica.
@immutable
class ProductPricePoint extends Equatable {
  /// Cria um ponto de preço.
  const ProductPricePoint({
    required this.date,
    required this.unitPrice,
    required this.quantity,
    required this.totalPrice,
    required this.establishmentName,
    required this.establishmentCnpj,
    required this.receiptId,
  });

  /// Data da compra.
  final DateTime date;

  /// Preço unitário efetivo pago.
  final double unitPrice;

  /// Quantidade comprada.
  final double quantity;

  /// Valor total pago (unitário × quantidade, já com descontos).
  final double totalPrice;

  /// Nome do estabelecimento onde foi comprado.
  final String establishmentName;

  /// CNPJ do estabelecimento, quando disponível.
  final String establishmentCnpj;

  /// ID do cupom fiscal vinculado.
  final String receiptId;

  @override
  List<Object?> get props => [
        date,
        unitPrice,
        quantity,
        totalPrice,
        establishmentName,
        establishmentCnpj,
        receiptId,
      ];
}

/// Histórico de preços agregado de um produto normalizado entre cupons.
@immutable
class ProductPriceHistory extends Equatable {
  /// Cria um histórico de preços.
  const ProductPriceHistory({
    required this.normalizedKey,
    required this.displayName,
    required this.points,
    required this.averagePrice,
    required this.minPrice,
    required this.maxPrice,
    required this.latestPrice,
    required this.firstPrice,
    required this.priceVariationPercent,
    required this.cheapestPoint,
    required this.totalSpent,
    required this.purchaseCount,
  });

  /// Chave normalizada usada para agrupar o produto.
  final String normalizedKey;

  /// Nome legível para exibição.
  final String displayName;

  /// Pontos de compra ordenados por data ascendente.
  final List<ProductPricePoint> points;

  /// Preço unitário médio ponderado pela quantidade.
  final double averagePrice;

  /// Menor preço unitário registrado.
  final double minPrice;

  /// Maior preço unitário registrado.
  final double maxPrice;

  /// Preço unitário da compra mais recente.
  final double latestPrice;

  /// Preço unitário da compra mais antiga.
  final double firstPrice;

  /// Variação percentual entre o primeiro e o último preço.
  final double priceVariationPercent;

  /// Ponto de compra mais barato (desempate pela data mais recente).
  final ProductPricePoint cheapestPoint;

  /// Valor total gasto com o produto no período.
  final double totalSpent;

  /// Quantidade de compras do produto.
  final int purchaseCount;

  @override
  List<Object?> get props => [
        normalizedKey,
        displayName,
        points,
        averagePrice,
        minPrice,
        maxPrice,
        latestPrice,
        firstPrice,
        priceVariationPercent,
        cheapestPoint,
        totalSpent,
        purchaseCount,
      ];
}

/// Ranking de produtos onde o usuário mais gastou.
@immutable
class ProductSpendRanking extends Equatable {
  /// Cria um item de ranking por gasto.
  const ProductSpendRanking({
    required this.normalizedKey,
    required this.displayName,
    required this.totalSpent,
    required this.purchaseCount,
    required this.averageUnitPrice,
  });

  /// Chave normalizada do produto.
  final String normalizedKey;

  /// Nome legível para exibição.
  final String displayName;

  /// Valor total gasto.
  final double totalSpent;

  /// Quantidade de compras.
  final int purchaseCount;

  /// Preço unitário médio ponderado pela quantidade.
  final double averageUnitPrice;

  @override
  List<Object?> get props => [
        normalizedKey,
        displayName,
        totalSpent,
        purchaseCount,
        averageUnitPrice,
      ];
}

/// Ranking de estabelecimentos onde o usuário mais gastou.
@immutable
class EstablishmentRanking extends Equatable {
  /// Cria um item de ranking de estabelecimento.
  const EstablishmentRanking({
    required this.establishmentKey,
    required this.establishmentName,
    required this.establishmentCnpj,
    required this.totalSpent,
    required this.visitCount,
    required this.averageTicket,
  });

  /// Chave de agrupamento (CNPJ normalizado ou nome normalizado).
  final String establishmentKey;

  /// Nome de exibição do estabelecimento.
  final String establishmentName;

  /// CNPJ original, quando disponível.
  final String establishmentCnpj;

  /// Valor total gasto no estabelecimento.
  final double totalSpent;

  /// Quantidade de visitas/cupons.
  final int visitCount;

  /// Ticket médio por visita.
  final double averageTicket;

  @override
  List<Object?> get props => [
        establishmentKey,
        establishmentName,
        establishmentCnpj,
        totalSpent,
        visitCount,
        averageTicket,
      ];
}

/// Resultado completo da análise de preços e inflação pessoal via NFC-e.
@immutable
class ReceiptPriceAnalytics extends Equatable {
  /// Cria o resultado da análise.
  const ReceiptPriceAnalytics({
    required this.totalReceiptsAnalyzed,
    required this.totalItemsAnalyzed,
    required this.personalInflationPercent,
    required this.productHistories,
    required this.topProductsBySpend,
    required this.topProductsByFrequency,
    required this.establishmentRankings,
  });

  /// Quantidade de cupons analisados.
  final int totalReceiptsAnalyzed;

  /// Quantidade de itens analisados (após filtros).
  final int totalItemsAnalyzed;

  /// Inflação pessoal ponderada pelos produtos com histórico de preço.
  final double personalInflationPercent;

  /// Produtos com histórico de preço (>= 2 ocorrências).
  final List<ProductPriceHistory> productHistories;

  /// Top produtos onde mais se gastou.
  final List<ProductSpendRanking> topProductsBySpend;

  /// Top produtos mais comprados.
  final List<ProductSpendRanking> topProductsByFrequency;

  /// Ranking de estabelecimentos.
  final List<EstablishmentRanking> establishmentRankings;

  @override
  List<Object?> get props => [
        totalReceiptsAnalyzed,
        totalItemsAnalyzed,
        personalInflationPercent,
        productHistories,
        topProductsBySpend,
        topProductsByFrequency,
        establishmentRankings,
      ];
}
