import 'package:flutter/foundation.dart';

/// Resultado da análise de uma entrada rápida por texto ou voz.
///
/// A classe é mutável apenas via [copyWith], mantendo os valores
/// pré-analisados separados do texto bruto para permitir ajustes
/// manuais no preview antes de salvar.
@immutable
class ParsedQuickEntry {
  const ParsedQuickEntry({
    required this.amount,
    required this.description,
    required this.isExpense,
    required this.date,
    required this.paymentMethod,
    required this.rawText,
    required this.confidence,
    this.matchedCardId,
    this.matchedCardName,
    this.suggestedCategoryId,
    this.suggestedCategoryName,
  });

  /// Valor monetário extraído (sempre positivo).
  final double amount;

  /// Descrição limpa e capitalizada do lançamento.
  final String description;

  /// `true` para despesa, `false` para receita.
  final bool isExpense;

  /// Data sugerida para o lançamento.
  final DateTime date;

  /// Método de pagamento conforme [PaymentMethods].
  final String paymentMethod;

  /// Texto original digitado ou reconhecido pela fala.
  final String rawText;

  /// Confiança geral da análise (0.0 a 1.0).
  final double confidence;

  /// ID do cartão de crédito detectado no texto, se houver.
  final String? matchedCardId;

  /// Nome do cartão de crédito detectado no texto, se houver.
  final String? matchedCardName;

  /// ID da categoria sugerida, se houver.
  final String? suggestedCategoryId;

  /// Nome da categoria sugerida, se houver.
  final String? suggestedCategoryName;

  /// Retorna uma cópia com os campos opcionalmente substituídos.
  ParsedQuickEntry copyWith({
    double? amount,
    String? description,
    bool? isExpense,
    DateTime? date,
    String? paymentMethod,
    String? rawText,
    double? confidence,
    String? matchedCardId,
    String? matchedCardName,
    String? suggestedCategoryId,
    String? suggestedCategoryName,
  }) {
    return ParsedQuickEntry(
      amount: amount ?? this.amount,
      description: description ?? this.description,
      isExpense: isExpense ?? this.isExpense,
      date: date ?? this.date,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      rawText: rawText ?? this.rawText,
      confidence: confidence ?? this.confidence,
      matchedCardId: matchedCardId ?? this.matchedCardId,
      matchedCardName: matchedCardName ?? this.matchedCardName,
      suggestedCategoryId: suggestedCategoryId ?? this.suggestedCategoryId,
      suggestedCategoryName:
          suggestedCategoryName ?? this.suggestedCategoryName,
    );
  }

  @override
  String toString() {
    return 'ParsedQuickEntry(amount: $amount, description: $description, '
        'isExpense: $isExpense, date: $date, paymentMethod: $paymentMethod, '
        'rawText: $rawText, confidence: $confidence, '
        'matchedCardId: $matchedCardId, matchedCardName: $matchedCardName, '
        'suggestedCategoryId: $suggestedCategoryId, '
        'suggestedCategoryName: $suggestedCategoryName)';
  }
}
