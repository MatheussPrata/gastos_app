import 'package:kuanto_app/features/categories/models/category_models.dart';
import 'package:kuanto_app/features/credit_cards/models/credit_card_model.dart';
import 'package:kuanto_app/features/quick_entry/models/parsed_quick_entry.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart'
    hide Category;

/// Analisa texto em linguagem natural (português do Brasil) e extrai os
/// dados de uma transação financeira.
///
/// O parser é puro e recebe [now] explicitamente para ser determinístico
/// em testes. Quando [now] é nulo, usa [DateTime.now] como fallback.
class NaturalLanguageParser {
  /// Cria um parser usando [now] como referência de data/hora.
  NaturalLanguageParser({DateTime? now}) : _now = now ?? DateTime.now();

  final DateTime _now;

  static const List<String> _incomeMarkers = [
    'recebi',
    'ganhei',
    'salário',
    'salario',
    'renda',
    'pix recebido',
    'depósito',
    'deposito',
    'reembolso',
    'freelance',
    'venda',
  ];

  static const Map<String, String> _paymentMethodKeywords = {
    'pix': PaymentMethods.pix,
    'transferência': PaymentMethods.pix,
    'transferencia': PaymentMethods.pix,
    'transferi': PaymentMethods.pix,
    'ted': PaymentMethods.pix,
    'doc': PaymentMethods.pix,
    'crédito': PaymentMethods.creditCard,
    'credito': PaymentMethods.creditCard,
    'cartão de crédito': PaymentMethods.creditCard,
    'cartao de credito': PaymentMethods.creditCard,
    'débito': PaymentMethods.debitCard,
    'debito': PaymentMethods.debitCard,
    'cartão de débito': PaymentMethods.debitCard,
    'cartao de debito': PaymentMethods.debitCard,
    'dinheiro': PaymentMethods.money,
    'espécie': PaymentMethods.money,
    'especie': PaymentMethods.money,
    'boleto': PaymentMethods.boleto,
  };

  static const Map<String, List<String>> _categoryKeywords = {
    'Alimentação': [
      'almoço',
      'almoco',
      'jantar',
      'café',
      'cafe',
      'lanche',
      'mercado',
      'supermercado',
      'padaria',
      'açougue',
      'acougue',
      'pizza',
      'hamburguer',
      'hambúrguer',
      'restaurante',
      'ifood',
      'rappi',
      'uber eats',
    ],
    'Transporte': [
      'uber',
      '99',
      'taxi',
      'táxi',
      'ônibus',
      'onibus',
      'metrô',
      'metro',
      'combustível',
      'combustivel',
      'gasolina',
      'estacionamento',
      'pedágio',
      'pedagio',
      'passagem',
    ],
    'Moradia': [
      'aluguel',
      'condomínio',
      'condominio',
      'iptu',
      'luz',
      'água',
      'agua',
      'gás',
      'gas',
      'internet',
      'telefone',
      'manutenção',
      'manutencao',
    ],
    'Lazer': [
      'cinema',
      'show',
      'bar',
      'viagem',
      'hotel',
      'passeio',
      'jogo',
      'streaming',
      'netflix',
      'spotify',
      'ingresso',
    ],
    'Saúde': [
      'farmácia',
      'farmacia',
      'remédio',
      'remedio',
      'médico',
      'medico',
      'consulta',
      'exame',
      'hospital',
      'dentista',
      'terapia',
    ],
    'Salário': [
      'salário',
      'salario',
      'pagamento',
      'proventos',
      'freelance',
      'reembolso',
      'depósito',
      'deposito',
    ],
    'Outros': [
      'outro',
      'diversos',
      'variações',
      'variacoes',
    ],
  };

  static final RegExp _currencyRegex = RegExp(
    r'R\$\s*([\d.]+(?:,\d+)?|[\d,]+(?:\.\d+)?|\d+)',
    caseSensitive: false,
  );
  static final RegExp _numberWithUnitRegex = RegExp(
    r'\b(\d+(?:[.,]\d+)?)\s*(?:reais?)\b',
    caseSensitive: false,
  );
  static final RegExp _decimalNumberRegex = RegExp(
    r'\b\d{1,3}(?:\.\d{3})+|\d+[,\.]\d{2,3}\b',
  );
  static final RegExp _standaloneNumberRegex = RegExp(r'\b\d+\b');
  static final RegExp _dateSlashRegex = RegExp(
    r'\b(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2,4}))?\b',
  );
  static final RegExp _dayOfMonthRegex = RegExp(
    r'\bdia\s+(\d{1,2})\b',
    caseSensitive: false,
  );

  /// Analisa [text] e retorna um [ParsedQuickEntry].
  ///
  /// [cards] e [categories] são usados para sugerir cartão e categoria.
  /// [history] é opcional e aumenta a confiança quando a descrição já
  /// apareceu em transações anteriores.
  ParsedQuickEntry parse(
    String text, {
    List<CreditCardItem> cards = const [],
    List<Category> categories = const [],
    List<Transaction> history = const [],
  }) {
    final raw = text.trim();
    final lower = raw.toLowerCase();
    final normalized = _normalize(raw);

    final isExpense = _detectExpense(normalized);
    final amount = _extractAmount(lower) ?? 0;
    final date = _extractDate(normalized);
    final paymentMethod = _detectPaymentMethod(normalized);
    final matchedCard = _matchCreditCard(normalized, cards);
    final category = _suggestCategory(
      normalized,
      categories: categories,
      isExpense: isExpense,
      history: history,
    );
    final description = _cleanDescription(
      lower,
      amount: amount,
      paymentMethod: paymentMethod,
      matchedCard: matchedCard,
    );
    final confidence = _calculateConfidence(
      raw: raw,
      amount: amount,
      description: description,
      category: category,
    );

    final effectivePaymentMethod = matchedCard != null
        ? PaymentMethods.creditCard
        : paymentMethod;

    return ParsedQuickEntry(
      amount: amount,
      description: description,
      isExpense: isExpense,
      date: date,
      paymentMethod: effectivePaymentMethod,
      rawText: raw,
      confidence: confidence,
      matchedCardId: matchedCard?.id,
      matchedCardName: matchedCard?.name,
      suggestedCategoryId: category?.id,
      suggestedCategoryName: category?.name,
    );
  }

  String _normalize(String text) {
    return text
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('à', 'a')
        .replaceAll('ã', 'a')
        .replaceAll('â', 'a')
        .replaceAll('é', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ô', 'o')
        .replaceAll('õ', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ç', 'c')
        .replaceAll(r'R$', r'R$')
        .trim();
  }

  bool _detectExpense(String normalized) {
    for (final marker in _incomeMarkers) {
      if (normalized.contains(marker)) return false;
    }
    return true;
  }

  double? _extractAmount(String normalized) {
    final currency = _currencyRegex.firstMatch(normalized);
    if (currency != null) {
      return _parseNumber(currency.group(1)!);
    }

    final withUnit = _numberWithUnitRegex.firstMatch(normalized);
    if (withUnit != null) {
      return _parseNumber(withUnit.group(1)!);
    }

    final decimal = _decimalNumberRegex.firstMatch(normalized);
    if (decimal != null) {
      return _parseNumber(decimal.group(0)!);
    }

    final standalone = _standaloneNumberRegex.firstMatch(normalized);
    if (standalone != null) {
      return _parseNumber(standalone.group(0)!);
    }

    return null;
  }

  double _parseNumber(String value) {
    final cleaned = value.trim();
    final commaIndex = cleaned.indexOf(',');
    final dotIndex = cleaned.indexOf('.');

    if (commaIndex >= 0 && dotIndex >= 0) {
      // Formato brasileiro: 1.234,56
      final onlyDecimal = cleaned.replaceAll('.', '').replaceAll(',', '.');
      return double.tryParse(onlyDecimal) ?? 0;
    }

    if (commaIndex >= 0) {
      final onlyDecimal = cleaned.replaceAll(',', '.');
      return double.tryParse(onlyDecimal) ?? 0;
    }

    if (dotIndex >= 0) {
      final decimals = cleaned.substring(dotIndex + 1);
      if (decimals.length == 3) {
        // Milhar: 1.250
        final withoutDot = cleaned.replaceAll('.', '');
        return double.tryParse(withoutDot) ?? 0;
      }
      // Decimal americano: 12.50
      return double.tryParse(cleaned) ?? 0;
    }

    return double.tryParse(cleaned) ?? 0;
  }

  DateTime _extractDate(String normalized) {
    if (normalized.contains('hoje')) return _now;
    if (normalized.contains('anteontem')) {
      return _now.subtract(const Duration(days: 2));
    }
    if (normalized.contains('ontem')) {
      return _now.subtract(const Duration(days: 1));
    }

    final slash = _dateSlashRegex.firstMatch(normalized);
    if (slash != null) {
      final day = int.parse(slash.group(1)!);
      final month = int.parse(slash.group(2)!);
      final yearGroup = slash.group(3);
      final year = yearGroup == null
          ? _now.year
          : (yearGroup.length == 2
              ? 2000 + int.parse(yearGroup)
              : int.parse(yearGroup));
      final candidate = DateTime(year, month, day);
      if (candidate.isAfter(_now.add(const Duration(days: 365 * 5)))) {
        return DateTime(_now.year, month, day);
      }
      return candidate;
    }

    final dayOfMonth = _dayOfMonthRegex.firstMatch(normalized);
    if (dayOfMonth != null) {
      final day = int.parse(dayOfMonth.group(1)!);
      final candidate = DateTime(_now.year, _now.month, day);
      if (candidate.isAfter(_now)) {
        return candidate.subtract(const Duration(days: 1));
      }
      return candidate;
    }

    return _now;
  }

  String _detectPaymentMethod(String normalized) {
    // Verifica palavras compostas primeiro para evitar que "cartão" genérico
    // sobrescreva "cartão de crédito" ou "cartão de débito".
    final compoundKeys = _paymentMethodKeywords.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final key in compoundKeys) {
      if (normalized.contains(key)) {
        return _paymentMethodKeywords[key]!;
      }
    }

    if (normalized.contains('cartao') || normalized.contains('cartão')) {
      return PaymentMethods.creditCard;
    }

    return PaymentMethods.money;
  }

  CreditCardItem? _matchCreditCard(
    String normalized,
    List<CreditCardItem> cards,
  ) {
    if (cards.isEmpty) return null;

    CreditCardItem? bestMatch;
    var bestLength = 0;

    for (final card in cards) {
      final name = _normalize(card.name);
      if (name.length < 2) continue;
      if (normalized.contains(name) && name.length > bestLength) {
        bestMatch = card;
        bestLength = name.length;
      }
    }

    return bestMatch;
  }

  Category? _suggestCategory(
    String normalized, {
    required List<Category> categories,
    required bool isExpense,
    required List<Transaction> history,
  }) {
    // Filtra categorias pelo tipo da transação.
    final eligible = categories
        .where((c) => c.isExpenseDefault == isExpense)
        .toList();

    if (eligible.isEmpty) return null;

    // Match exato ou parcial pelo nome da categoria.
    for (final category in eligible) {
      final name = _normalize(category.name);
      if (normalized.contains(name)) return category;
    }

    // Match por palavras-chave conhecidas.
    for (final entry in _categoryKeywords.entries) {
      for (final keyword in entry.value) {
        if (normalized.contains(keyword)) {
          return eligible.firstWhere(
            (c) => _normalize(c.name) == _normalize(entry.key),
            orElse: () => eligible.firstWhere(
              (c) => _normalize(c.name).contains(_normalize(entry.key)),
              orElse: () => eligible.first,
            ),
          );
        }
      }
    }

    // Sugere a partir do histórico de descrições similares.
    if (history.isNotEmpty) {
      final descriptionWords = normalized.split(RegExp(r'\s+'))
        ..removeWhere((w) => w.length < 3);
      for (final transaction in history.reversed) {
        final txDesc = _normalize(transaction.description);
        if (descriptionWords.any(txDesc.contains)) {
          return eligible.firstWhere(
            (c) => c.id == transaction.categoryId,
            orElse: () => eligible.first,
          );
        }
      }
    }

    // Fallback: primeira categoria padrão do tipo.
    return eligible.firstWhere(
      (c) => c.isDefault,
      orElse: () => eligible.first,
    );
  }

  String _cleanDescription(
    String normalized, {
    required double amount,
    required String paymentMethod,
    required CreditCardItem? matchedCard,
  }) {
    var cleaned = normalized;

    // Remove o valor monetário.
    cleaned = cleaned.replaceAll(_currencyRegex, ' ');
    cleaned = cleaned.replaceAll(_numberWithUnitRegex, ' ');
    if (amount > 0) {
      final amountPattern = amount == amount.truncateToDouble()
          ? amount.toInt().toString()
          : '${amount.truncate()}[.,]\\d{1,3}';
      cleaned = cleaned.replaceAll(
        RegExp(amountPattern, caseSensitive: false),
        ' ',
      );
    }

    // Remove data relativa e absoluta.
    cleaned = cleaned
        .replaceAll(RegExp(r'\bhoje\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bontem\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\banteontem\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bdia\s+\d{1,2}\b', caseSensitive: false), ' ')
        .replaceAll(_dateSlashRegex, ' ');

    // Remove formas de pagamento.
    final sortedKeys = _paymentMethodKeywords.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final key in sortedKeys) {
      cleaned = cleaned.replaceAll(
        RegExp(RegExp.escape(key), caseSensitive: false),
        ' ',
      );
    }
    cleaned = cleaned
        .replaceAll(RegExp(r'\bpaguei\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bgastei\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\brecebi\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bpaguei\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bgastei\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\brecebi\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bcartao\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bcartão\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bde\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bdo\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bda\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bdos\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bdas\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bno\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bna\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bem\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bpara\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bpra\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bpelo\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bpela\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\bcom\b', caseSensitive: false), ' ');

    // Remove nome do cartão detectado.
    if (matchedCard != null) {
      cleaned = cleaned.replaceAll(
        RegExp(
          RegExp.escape(_normalize(matchedCard.name)),
          caseSensitive: false,
        ),
        ' ',
      );
    }

    // Remove caracteres especiais restantes e capitaliza.
    cleaned = cleaned.replaceAll(
      RegExp(r'[^\p{L}\p{N}\s]', unicode: true),
      ' ',
    );
    final words = cleaned.split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty || w.length <= 1);

    if (words.isEmpty) return 'Lançamento';

    return words
        .map((w) => w.substring(0, 1).toUpperCase() + w.substring(1))
        .join(' ');
  }

  double _calculateConfidence({
    required String raw,
    required double amount,
    required String description,
    required Category? category,
  }) {
    var score = 0.0;
    if (amount > 0) score += 0.4;
    if (description.isNotEmpty && description != 'Lançamento') score += 0.3;
    if (category != null) score += 0.3;
    return score.clamp(0, 1);
  }
}
