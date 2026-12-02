import 'dart:convert';
import 'dart:typed_data';

import 'package:kuanto_app/features/imports/models/import_models.dart';
import 'package:kuanto_app/features/imports/services/installment_description_parser.dart';

/// Pure-Dart OFX statement parser supporting Brazilian banks.
///
/// Handles both SGML-style OFX (unclosed tags) and XML-style OFX.
/// Decoding tries UTF-8 first and falls back to Latin1 (ISO-8859-1).
class OfxParserService {
  OfxParserService._();

  static const _maxSizeBytes = 10 * 1024 * 1024; // 10 MB

  static StatementImportResult parse(Uint8List bytes, String fileName) {
    if (bytes.length > _maxSizeBytes) {
      return StatementImportResult(
        fileName: fileName,
        fileType: 'ofx',
        warnings: const [
          'Arquivo excede o limite de 10 MB e não foi processado.',
        ],
      );
    }

    final content = _decode(bytes);
    final detectedBank = _detectBank(content);
    final transactions = <ImportedTransaction>[];
    final warnings = <String>[];

    // Normalize line endings and remove XML self-closing noise.
    final normalized = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

    // Extract every <STMTTRN>...</STMTTRN> block.
    final blockPattern = RegExp(
      r'<STMTTRN>\s*(.*?)\s*</STMTTRN>',
      caseSensitive: false,
      dotAll: true,
    );

    final matches = blockPattern.allMatches(normalized);
    if (matches.isEmpty) {
      warnings.add('Nenhuma transação encontrada no arquivo OFX.');
    }

    var index = 0;
    for (final match in matches) {
      final block = match.group(1) ?? '';
      final parsed = _parseBlock(block, index);
      if (parsed == null) {
        warnings.add('Bloco de transação ${index + 1} ignorado (dados inválidos).');
      } else {
        transactions.add(parsed);
      }
      index++;
    }

    return StatementImportResult(
      fileName: fileName,
      fileType: 'ofx',
      detectedBank: detectedBank,
      transactions: transactions,
      warnings: warnings,
    );
  }

  static String _decode(Uint8List bytes) {
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } catch (_) {
      return latin1.decode(bytes, allowInvalid: true);
    }
  }

  static String? _detectBank(String content) {
    final org = _extractTag(content, 'ORG')?.toUpperCase();
    final bankId = _extractTag(content, 'BANKID')?.toUpperCase();

    if (org != null && org.contains('NUBANK')) return 'Nubank';
    if (org != null && org.contains('INTER')) return 'Inter';
    if (org != null && org.contains('ITAU')) return 'Itaú';
    if (org != null && org.contains('BRADESCO')) return 'Bradesco';
    if (org != null && org.contains('SANTANDER')) return 'Santander';
    if (org != null && org.contains('BANCO DO BRASIL')) return 'Banco do Brasil';

    if (bankId != null) {
      if (bankId.startsWith('260')) return 'Nubank';
      if (bankId.startsWith('077')) return 'Inter';
      if (bankId.startsWith('341')) return 'Itaú';
      if (bankId.startsWith('237')) return 'Bradesco';
      if (bankId.startsWith('033')) return 'Santander';
      if (bankId.startsWith('001')) return 'Banco do Brasil';
    }

    if (content.toUpperCase().contains('NUBANK')) return 'Nubank';
    if (content.toUpperCase().contains('BANCO INTER')) return 'Inter';
    if (content.toUpperCase().contains('ITAÚ')) return 'Itaú';
    if (content.toUpperCase().contains('BRADESCO')) return 'Bradesco';
    if (content.toUpperCase().contains('SANTANDER')) return 'Santander';
    if (content.toUpperCase().contains('BANCO DO BRASIL')) {
      return 'Banco do Brasil';
    }

    return null;
  }

  static ImportedTransaction? _parseBlock(String block, int index) {
    final type = _extractTag(block, 'TRNTYPE');
    final amountRaw = _extractTag(block, 'TRNAMT');
    final dateRaw = _extractTag(block, 'DTPOSTED');
    final name = _extractTag(block, 'NAME') ?? '';
    final memo = _extractTag(block, 'MEMO') ?? '';
    final fitId = _extractTag(block, 'FITID');

    final rawDescription = _chooseDescription(name, memo);

    if (amountRaw == null || dateRaw == null || rawDescription.isEmpty) {
      return null;
    }

    final amount = _parseAmount(amountRaw);
    if (amount == null) return null;

    final date = _parseDate(dateRaw);
    if (date == null) return null;

    final isExpense = _isExpenseFromType(type, amount);
    final absAmount = amount.abs();

    final installment = InstallmentDescriptionParser.parse(rawDescription);

    return ImportedTransaction(
      id: 'ofx-$index',
      date: date,
      amount: absAmount,
      isExpense: isExpense,
      rawDescription: rawDescription,
      description: installment.baseDescription,
      fitId: fitId,
      currentInstallment: installment.currentInstallment,
      totalInstallments: installment.totalInstallments,
      expandInstallments: installment.hasInstallment,
    );
  }

  /// Extracts the value of an SGML or XML tag. Handles both
  /// `<TAG>value</TAG>` and `<TAG>value` (unclosed) variants.
  static String? _extractTag(String content, String tag) {
    final pattern = RegExp(
      r'<' + tag + r'>\s*(.*?)\s*(?:</' + tag + r'>|$)',
      caseSensitive: false,
      dotAll: true,
    );
    final match = pattern.firstMatch(content);
    if (match == null) return null;

    var value = match.group(1) ?? '';
    // If the next tag starts before the closing tag, trim at that point.
    final nextTag = RegExp(r'<[A-Z][A-Z0-9]*>', caseSensitive: false);
    final next = nextTag.firstMatch(value);
    if (next != null) {
      value = value.substring(0, next.start);
    }
    return value.trim();
  }

  static DateTime? _parseDate(String raw) {
    // YYYYMMDD or YYYYMMDDHHMMSS or YYYYMMDDHHMMSS.000
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8) return null;

    final year = int.tryParse(digits.substring(0, 4));
    final month = int.tryParse(digits.substring(4, 6));
    final day = int.tryParse(digits.substring(6, 8));

    if (year == null || month == null || day == null) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;

    try {
      return DateTime(year, month, day);
    } catch (_) {
      return null;
    }
  }

  static bool _isExpenseFromType(String? type, double signedAmount) {
    if (type != null) {
      final upper = type.toUpperCase();
      if (upper == 'DEBIT' || upper == 'PAYMENT') return true;
      if (upper == 'CREDIT' || upper == 'DEP') return false;
    }
    return signedAmount < 0;
  }

  static String _chooseDescription(String name, String memo) {
    final nameClean = _cleanDescription(name);
    final memoClean = _cleanDescription(memo);

    // Prefer the field that contains installment information.
    if (InstallmentDescriptionParser.parse(memoClean).hasInstallment) {
      return memoClean;
    }
    return nameClean.isNotEmpty ? nameClean : memoClean;
  }

  /// Parses an OFX amount. OFX values use a dot as decimal separator, but some
  /// Brazilian banks export with a comma. The logic normalizes to a double.
  static double? _parseAmount(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;

    final hasDot = value.contains('.');
    final hasComma = value.contains(',');

    String normalized;
    if (hasComma && hasDot) {
      // Ambiguous: assume BRL thousand separator is dot, decimal is comma.
      normalized = value.replaceAll('.', '').replaceAll(',', '.');
    } else if (hasComma) {
      normalized = value.replaceAll(',', '.');
    } else {
      normalized = value;
    }

    return double.tryParse(normalized);
  }

  static String _cleanDescription(String value) {
    return value
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^\s+|\s+$'), '')
        .trim();
  }
}
