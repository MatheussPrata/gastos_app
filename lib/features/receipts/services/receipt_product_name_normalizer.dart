/// Normalizador de nomes de produtos extraídos de cupons fiscais NFC-e.
///
/// Converte nomes ruidosos em uma chave consistente para agrupamento,
/// preservando unidades de peso/volume de forma padronizada.
class ReceiptProductNameNormalizer {
  /// Cria o normalizador com as configurações padrão.
  const ReceiptProductNameNormalizer();

  /// Normaliza [rawName] retornando uma chave em minúsculas, sem acentos,
  /// sem pontuação excessiva e com unidades padronizadas.
  String normalize(String rawName) {
    var text = rawName.toLowerCase().trim();
    text = _removeAccents(text);
    text = _standardizeUnits(text);
    text = _cleanNoise(text);
    text = _collapseSpaces(text);
    return text;
  }

  /// Retorna uma versão legível para exibição do nome normalizado.
  String displayName(String rawName) {
    final normalized = normalize(rawName);
    if (normalized.isEmpty) return rawName.trim();

    final words = normalized.split(' ');
    final buffer = StringBuffer();
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (word.isEmpty) continue;
      final displayWord = word.length == 1
          ? word.toUpperCase()
          : '${word[0].toUpperCase()}${word.substring(1)}';
      if (buffer.isNotEmpty) buffer.write(' ');
      buffer.write(displayWord);
    }
    return buffer.toString();
  }

  String _removeAccents(String input) {
    return input
        .replaceAll(RegExp('[áàâãä]'), 'a')
        .replaceAll(RegExp('[éèêë]'), 'e')
        .replaceAll(RegExp('[íìîï]'), 'i')
        .replaceAll(RegExp('[óòôõö]'), 'o')
        .replaceAll(RegExp('[úùûü]'), 'u')
        .replaceAll(RegExp('[ç]'), 'c')
        .replaceAll(RegExp('[ñ]'), 'n');
  }

  /// Padroniza unidades comuns de peso e volume para formas curtas e
  /// consistentes (ex.: 1 LT -> 1l, 500 GR -> 500g, 1 KG -> 1kg).
  String _standardizeUnits(String input) {
    var text = input;

    text = text.replaceAllMapped(
      RegExp(r'\b(\d+)\s*(?:lt|ltr|litro|litros)\b'),
      (match) => '${match.group(1)}l',
    );
    text = text.replaceAllMapped(
      RegExp(r'\b(\d+)\s*(?:ml|mili|mililitro|mililitros)\b'),
      (match) => '${match.group(1)}ml',
    );
    text = text.replaceAllMapped(
      RegExp(r'\b(\d+)\s*(?:kg|quilo|quilos|kilo|kilos)\b'),
      (match) => '${match.group(1)}kg',
    );
    text = text.replaceAllMapped(
      RegExp(r'\b(\d+)\s*(?:gr|grama|gramas|g)\b'),
      (match) => '${match.group(1)}g',
    );
    text = text.replaceAllMapped(
      RegExp(r'\b(\d+)\s*(?:un|uni|unid|unidade|unidades)\b'),
      (match) => '${match.group(1)}un',
    );
    text = text.replaceAllMapped(
      RegExp(r'\b(\d+)\s*(?:cx|caixa|caixas)\b'),
      (match) => '${match.group(1)}cx',
    );

    return text;
  }

  /// Remove ruídos comuns de cupons fiscais: asteriscos, pontuação excessiva,
  /// hífens soltos e caracteres especiais, deixando apenas letras, dígitos e
  /// espaços.
  String _cleanNoise(String input) {
    var text = input
        .replaceAll('*', ' ')
        .replaceAll('#', ' ')
        .replaceAll('%', ' ')
        .replaceAll('&', ' ')
        .replaceAll('/', ' ')
        .replaceAll(r'\', ' ')
        .replaceAll('|', ' ')
        .replaceAll('(', ' ')
        .replaceAll(')', ' ')
        .replaceAll('[', ' ')
        .replaceAll(']', ' ')
        .replaceAll('{', ' ')
        .replaceAll('}', ' ')
        .replaceAll('?', ' ')
        .replaceAll('!', ' ')
        .replaceAll('+', ' ')
        .replaceAll('=', ' ')
        .replaceAll('"', ' ')
        .replaceAll("'", ' ')
        .replaceAll('`', ' ')
        .replaceAll(':', ' ')
        .replaceAll(';', ' ')
        .replaceAll(',', ' ')
        .replaceAll('.', ' ');

    text = text.replaceAllMapped(
      RegExp(r'\b\d{2}\.\d{3}\.\d{3}/\d{4}-\d{2}\b'),
      (_) => ' ',
    );

    text = text.replaceAll(RegExp('(?<![a-z0-9])-(?![a-z0-9])'), ' ');
    text = text.replaceAll('-', ' ');

    return text;
  }

  String _collapseSpaces(String input) {
    return input.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
