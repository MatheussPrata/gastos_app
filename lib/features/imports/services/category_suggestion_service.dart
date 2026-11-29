import 'package:gastos_app/features/categories/models/category_models.dart' as cat;
import 'package:gastos_app/features/transactions/models/transaction_models.dart';

/// Suggests a category for an imported transaction based on the user's own
/// history and a small keyword-based fallback dictionary.
class CategorySuggestionService {
  CategorySuggestionService._();

  /// Keyword -> suggested category name (matched against user categories).
  static final Map<String, List<String>> _keywordMap = {
    'Alimentação': [
      'supermercado', 'mercado', 'restaurante', 'lanche', 'padaria',
      'ifood', 'uber eats', 'rappi', 'açougue', 'acougue', 'hortifruti',
    ],
    'Transporte': [
      'uber', '99', 'taxi', 'taxí', 'combustível', 'combustivel', 'posto',
      'estacionamento', 'pedágio', 'pedagio', 'passagem', 'ônibus', 'onibus',
      'metrô', 'metro',
    ],
    'Moradia': [
      'aluguel', 'condomínio', 'condominio', 'iptu', 'energia', 'eletricidade',
      'água', 'agua', 'gás', 'gas', 'internet', 'telefone', 'material de',
    ],
    'Saúde': [
      'farmácia', 'farmacia', 'remédio', 'remedio', 'médico', 'medico',
      'dentista', 'consulta', 'exame', 'hospital', 'plano de saúde',
    ],
    'Lazer': [
      'cinema', 'teatro', 'show', 'streaming', 'netflix', 'spotify',
      'hbo', 'prime video', 'disney', 'youtube', 'jogo', 'viagem', 'hotel',
    ],
    'Vestuário': [
      'roupa', 'calçado', 'calcado', 'camiseta', 'jaqueta', 'loja', 'shopping',
    ],
    'Educação': [
      'escola', 'faculdade', 'curso', 'livro', 'material escolar', 'mensalidade',
    ],
    'Receitas': [
      'salário', 'salario', 'rendimento', 'dividendo', 'reembolso', 'cashback',
      'depósito', 'deposito', 'transferência recebida', 'transferencia recebida',
    ],
  };

  /// Suggests a category id for [description] and [isExpense] using:
  /// 1. The most frequent matching category from [history].
  /// 2. Keyword-based fallback against [availableCategories].
  static String? suggestCategory({
    required String description,
    required bool isExpense,
    required List<Transaction> history,
    required List<cat.Category> availableCategories,
  }) {
    if (availableCategories.isEmpty) return null;

    final normalized = _normalize(description);
    if (normalized.isEmpty) return null;

    // Filter history by transaction type and similar description.
    final matches = <String, int>{};
    for (final tx in history) {
      if (tx.isExpense != isExpense) continue;
      final txNorm = _normalize(tx.description);
      if (_isSimilar(normalized, txNorm) && tx.categoryId != null) {
        matches[tx.categoryId!] = (matches[tx.categoryId!] ?? 0) + 1;
      }
    }

    if (matches.isNotEmpty) {
      final best = matches.entries
          .reduce((a, b) => a.value > b.value ? a : b)
          .key;
      if (availableCategories.any((c) => c.id == best)) return best;
    }

    // Fallback keyword matching.
    final filtered = availableCategories
        .where((c) => c.isExpenseDefault == isExpense)
        .toList();

    for (final entry in _keywordMap.entries) {
      for (final keyword in entry.value) {
        if (normalized.contains(keyword)) {
          final match = filtered.firstWhere(
            (c) => _normalize(c.name) == _normalize(entry.key),
            orElse: () => filtered.firstWhere(
              (c) => _normalize(c.name).contains(_normalize(entry.key)),
              orElse: () => const cat.Category(
                id: '',
                name: '',
                color: 0,
                icon: '',
              ),
            ),
          );
          if (match.id.isNotEmpty) return match.id;
        }
      }
    }

    return null;
  }

  /// Normalizes a string for matching.
  static String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// True when one normalized description is contained in the other or they
  /// share a significant word.
  static bool _isSimilar(String a, String b) {
    if (a == b) return true;
    if (a.contains(b) || b.contains(a)) return true;

    final wordsA = a.split(' ').where((w) => w.length > 3).toSet();
    final wordsB = b.split(' ').where((w) => w.length > 3).toSet();
    final intersection = wordsA.intersection(wordsB);
    return intersection.isNotEmpty;
  }
}
