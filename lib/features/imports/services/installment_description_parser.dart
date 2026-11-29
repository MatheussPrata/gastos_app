/// Result of parsing an installment mention from a transaction description.
class InstallmentParseResult {
  const InstallmentParseResult({
    required this.baseDescription,
    this.currentInstallment,
    this.totalInstallments,
  });

  final String baseDescription;
  final int? currentInstallment;
  final int? totalInstallments;

  bool get hasInstallment =>
      currentInstallment != null && totalInstallments != null;

  @override
  String toString() =>
      'InstallmentParseResult(baseDescription: $baseDescription, '
      'currentInstallment: $currentInstallment, '
      'totalInstallments: $totalInstallments)';
}

/// Extracts Brazilian credit-card installment information from a raw
/// description such as "Cama 4/12", "LOJA X 04/12", "Cama - PARC 4/12",
/// "Cama (4/12)", "Cama Parcela 4 de 12" or "Cama 4 de 12".
class InstallmentDescriptionParser {
  InstallmentDescriptionParser._();

  /// Matches patterns like:
  ///   - Cama 4/12
  ///   - Cama 04/12
  ///   - Cama - PARC 4/12
  ///   - Cama (4/12)
  ///   - Cama Parcela 4/12
  static final _slashPattern = RegExp(
    r'(?:^|\s)(?:parc(?:ela)?\.?\s*)?\(?\s*(\d{1,2})\s*/\s*(\d{1,2})\s*\)?(?:$|\s)',
    caseSensitive: false,
  );

  /// Matches patterns like:
  ///   - Cama Parcela 4 de 12
  ///   - Cama 4 de 12
  static final _wordPattern = RegExp(
    r'(?:^|\s)(?:parc(?:ela)?\.?\s+)?(\d{1,2})\s+de\s+(\d{1,2})(?:$|\s)',
    caseSensitive: false,
  );

  /// Looks like a date (dd/MM or dd/MM/yy or dd/MM/yyyy).
  static final _datePattern = RegExp(
    r'\b\d{1,2}[/.]\d{1,2}(?:[/.]\d{2,4})?\b',
  );

  /// Parses [rawDescription] and returns the clean base description plus
  /// installment info when present and valid.
  static InstallmentParseResult parse(String rawDescription) {
    final trimmed = rawDescription.trim();
    if (trimmed.isEmpty) {
      return const InstallmentParseResult(baseDescription: '');
    }

    // Prefer the explicit "parcela X de Y" form, then the slash form.
    Match? match = _wordPattern.firstMatch(trimmed);
    match ??= _slashPattern.firstMatch(trimmed);

    if (match == null) {
      return InstallmentParseResult(baseDescription: _clean(trimmed));
    }

    final current = int.tryParse(match.group(1) ?? '');
    final total = int.tryParse(match.group(2) ?? '');

    if (!_isValid(current, total)) {
      return InstallmentParseResult(baseDescription: _clean(trimmed));
    }

    // Make sure we are not matching a date such as "Compra 15/03/2026".
    if (_looksLikeDate(match, trimmed)) {
      return InstallmentParseResult(baseDescription: _clean(trimmed));
    }

    final base = _removeMatch(trimmed, match);

    return InstallmentParseResult(
      baseDescription: _clean(base),
      currentInstallment: current,
      totalInstallments: total,
    );
  }

  static bool _isValid(int? current, int? total) {
    if (current == null || total == null) return false;
    if (current < 1 || total < 2) return false;
    if (current > total) return false;
    if (total > 60) return false;
    return true;
  }

  /// Removes the matched installment text from [value], including any
  /// leading separator or textual prefix (e.g. "PARC", "Parcela").
  static String _removeMatch(String value, Match match) {
    var start = match.start;
    var end = match.end;

    // Also strip a leading dash or parenthesis that may have been left behind.
    while (start > 0 && _isSeparator(value[start - 1])) {
      start--;
    }
    while (end < value.length && _isSeparator(value[end])) {
      end++;
    }

    return '${value.substring(0, start)} ${value.substring(end)}';
  }

  static bool _isSeparator(String char) =>
      char == '-' || char == '/' || char == ' ' || char == '(' || char == ')';

  /// Heuristic to avoid treating dates as installments.
  static bool _looksLikeDate(Match match, String full) {
    final candidate = match.group(0)!;

    // If the candidate contains a 4-digit year, it's almost certainly a date.
    if (RegExp(r'\d{4}').hasMatch(candidate)) return true;

    // If the full string contains a full dd/MM/yyyy (or similar) date that
    // overlaps the candidate, treat it as a date.
    final fullDatePattern = RegExp(r'\b\d{1,2}[/.]\d{1,2}[/.]\d{2,4}\b');
    for (final dateMatch in fullDatePattern.allMatches(full)) {
      final overlap =
          candidate.contains(dateMatch.group(0)!) ||
          dateMatch.group(0)!.contains(candidate.trim());
      if (overlap) return true;
    }

    return false;
  }

  static String _clean(String value) {
    return value
        .replaceAll(RegExp(r'[-_/]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\(\s*\)'), '')
        .trim();
  }
}
