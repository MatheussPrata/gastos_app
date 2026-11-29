import 'dart:convert';
import 'dart:typed_data';

import 'package:gastos_app/features/imports/models/import_models.dart';
import 'package:gastos_app/features/imports/services/installment_description_parser.dart';

/// Pure-Dart CSV statement parser supporting common Brazilian banks.
///
/// Auto-detects delimiter, encoding and layout. Supports both BRL and USD
/// number formats and the date formats dd/MM/yyyy and yyyy-MM-dd.
class CsvParserService {
  CsvParserService._();

  static const _maxSizeBytes = 10 * 1024 * 1024; // 10 MB

  static StatementImportResult parse(Uint8List bytes, String fileName) {
    if (bytes.length > _maxSizeBytes) {
      return StatementImportResult(
        fileName: fileName,
        fileType: 'csv',
        warnings: const [
          'Arquivo excede o limite de 10 MB e não foi processado.',
        ],
      );
    }

    final content = _decode(bytes);
    final lines = _splitLines(content);
    if (lines.isEmpty) {
      return StatementImportResult(
        fileName: fileName,
        fileType: 'csv',
        warnings: const ['Arquivo CSV vazio.'],
      );
    }

    final delimiter = _detectDelimiter(lines);
    final rows = lines
        .where((l) => l.trim().isNotEmpty)
        .map((l) => _parseLine(l, delimiter))
        .toList();

    if (rows.length < 2) {
      return StatementImportResult(
        fileName: fileName,
        fileType: 'csv',
        warnings: const ['Arquivo CSV não contém dados suficientes.'],
      );
    }

    final detectedBank = _detectBank(rows);
    final header = rows.first.map((c) => c.trim().toLowerCase()).toList();
    final dataRows = rows.skip(1).toList();

    final dateIndex = _findColumnIndex(header, [
      'data', 'date', 'data transação', 'data da transacao',
      'data da transação', 'dt', 'data compra',
    ]);
    final descIndex = _findColumnIndex(header, [
      'descricao', 'descrição', 'description', 'estabelecimento',
      'lancamento', 'lançamento', 'nome', 'detalhe', 'historico',
      'histórico', 'memo',
    ]);
    final amountIndex = _findColumnIndex(header, [
      'valor', 'amount', 'valor transação', 'valor da transacao',
      'valor da transação', r'valor (R$)', r'valor(us$)', r'valor (us$)',
    ]);
    final typeIndex = _findColumnIndex(header, [
      'tipo', 'type', 'entrada/saida', 'entrada/saída', 'natureza',
    ]);

    if (dateIndex == null || descIndex == null || amountIndex == null) {
      return StatementImportResult(
        fileName: fileName,
        fileType: 'csv',
        detectedBank: detectedBank,
        warnings: const [
          'Não foi possível identificar as colunas de data, descrição e/ou valor.',
        ],
      );
    }

    final transactions = <ImportedTransaction>[];
    final warnings = <String>[];

    for (var i = 0; i < dataRows.length; i++) {
      final row = dataRows[i];
      if (row.length <= amountIndex) continue;

      final dateRaw = _safeGet(row, dateIndex);
      final descRaw = _safeGet(row, descIndex);
      final amountRaw = _safeGet(row, amountIndex);
      final typeRaw = typeIndex != null ? _safeGet(row, typeIndex) : null;

      if (dateRaw.isEmpty || amountRaw.isEmpty) continue;

      final date = _parseDate(dateRaw);
      if (date == null) {
        warnings.add('Linha ${i + 2}: data inválida "$dateRaw".');
        continue;
      }

      final amount = _parseAmount(amountRaw);
      if (amount == null) {
        warnings.add('Linha ${i + 2}: valor inválido "$amountRaw".');
        continue;
      }

      final rawDescription = _cleanDescription(descRaw);
      if (rawDescription.isEmpty) {
        warnings.add('Linha ${i + 2}: descrição vazia.');
        continue;
      }

      final isExpense = _isExpenseFromType(typeRaw, amount);
      final absAmount = amount.abs();

      final installment = InstallmentDescriptionParser.parse(rawDescription);

      transactions.add(ImportedTransaction(
        id: 'csv-$i',
        date: date,
        amount: absAmount,
        isExpense: isExpense,
        rawDescription: rawDescription,
        description: installment.baseDescription,
        currentInstallment: installment.currentInstallment,
        totalInstallments: installment.totalInstallments,
        expandInstallments: installment.hasInstallment,
      ));
    }

    return StatementImportResult(
      fileName: fileName,
      fileType: 'csv',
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

  static List<String> _splitLines(String content) {
    return content.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  }

  static String _detectDelimiter(List<String> lines) {
    final candidates = <String, int>{
      ';': 0,
      ',': 0,
      '\t': 0,
    };

    for (final line in lines.take(10)) {
      for (final entry in candidates.entries) {
        candidates[entry.key] = entry.value + line.split(entry.key).length - 1;
      }
    }

    return (candidates.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;
  }

  static List<String> _parseLine(String line, String delimiter) {
    final result = <String>[];
    final buffer = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < line.length; i++) {
      final char = line[i];

      if (char == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buffer.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
        continue;
      }

      if (char == delimiter && !inQuotes) {
        result.add(buffer.toString().trim());
        buffer.clear();
        continue;
      }

      buffer.write(char);
    }

    result.add(buffer.toString().trim());
    return result;
  }

  static String? _detectBank(List<List<String>> rows) {
    final sample = rows.take(5).map((r) => r.join(' ')).join(' ').toUpperCase();

    if (sample.contains('NUBANK')) return 'Nubank';
    if (sample.contains('BANCO INTER') || sample.contains('INTER MEDIUM')) {
      return 'Inter';
    }
    if (sample.contains('ITAÚ') || sample.contains('ITAU')) return 'Itaú';
    if (sample.contains('BRADESCO')) return 'Bradesco';
    if (sample.contains('SANTANDER')) return 'Santander';
    if (sample.contains('BANCO DO BRASIL')) return 'Banco do Brasil';

    return null;
  }

  static int? _findColumnIndex(List<String> header, List<String> candidates) {
    for (final candidate in candidates) {
      final normalizedCandidate = _normalizeHeader(candidate);
      for (var i = 0; i < header.length; i++) {
        final normalizedHeader = _normalizeHeader(header[i]);
        if (normalizedHeader == normalizedCandidate ||
            normalizedHeader.contains(normalizedCandidate)) {
          return i;
        }
      }
    }
    return null;
  }

  static String _normalizeHeader(String value) {
    return value
        .toLowerCase()
        .replaceAllMapped(
          RegExp(r'[àáâãäå]'),
          (m) => 'a',
        )
        .replaceAllMapped(
          RegExp(r'[èéêë]'),
          (m) => 'e',
        )
        .replaceAllMapped(
          RegExp(r'[ìíîï]'),
          (m) => 'i',
        )
        .replaceAllMapped(
          RegExp(r'[òóôõö]'),
          (m) => 'o',
        )
        .replaceAllMapped(
          RegExp(r'[ùúûü]'),
          (m) => 'u',
        )
        .replaceAllMapped(
          RegExp(r'[ç]'),
          (m) => 'c',
        )
        .replaceAllMapped(
          RegExp(r'[ñ]'),
          (m) => 'n',
        )
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _safeGet(List<String> row, int index) {
    if (index < 0 || index >= row.length) return '';
    return row[index];
  }

  static DateTime? _parseDate(String raw) {
    final normalized = raw.trim();

    // dd/MM/yyyy
    final brMatch = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(normalized);
    if (brMatch != null) {
      final day = int.tryParse(brMatch.group(1)!);
      final month = int.tryParse(brMatch.group(2)!);
      final year = int.tryParse(brMatch.group(3)!);
      if (day != null && month != null && year != null) {
        try {
          return DateTime(year, month, day);
        } catch (_) {
          return null;
        }
      }
    }

    // yyyy-MM-dd
    final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(normalized);
    if (isoMatch != null) {
      final year = int.tryParse(isoMatch.group(1)!);
      final month = int.tryParse(isoMatch.group(2)!);
      final day = int.tryParse(isoMatch.group(3)!);
      if (year != null && month != null && day != null) {
        try {
          return DateTime(year, month, day);
        } catch (_) {
          return null;
        }
      }
    }

    return null;
  }

  static double? _parseAmount(String raw) {
    var value = raw.trim().toUpperCase();
    if (value.isEmpty) return null;

    // Remove currency symbols.
    value = value.replaceAll(RegExp(r'R\$|\$'), '').trim();

    // BRL: thousand separator is dot, decimal is comma.
    // USD/ISO: thousand separator is comma, decimal is dot.
    final hasDotDecimal = RegExp(r'\.\d{2}$').hasMatch(value);
    final hasCommaDecimal = RegExp(r',\d{2}$').hasMatch(value);

    if (hasCommaDecimal && !hasDotDecimal) {
      // BRL format: 1.234,56 or 1234,56
      value = value.replaceAll('.', '').replaceAll(',', '.');
    } else if (hasDotDecimal && hasCommaDecimal) {
      // Ambiguous: choose the last separator as decimal.
      final lastDot = value.lastIndexOf('.');
      final lastComma = value.lastIndexOf(',');
      if (lastComma > lastDot) {
        value = value.replaceAll('.', '').replaceAll(',', '.');
      } else {
        value = value.replaceAll(',', '');
      }
    } else if (hasDotDecimal) {
      // USD/ISO
      value = value.replaceAll(',', '');
    } else {
      // Integer or no separators.
      value = value.replaceAll('.', '').replaceAll(',', '.');
    }

    return double.tryParse(value);
  }

  static bool _isExpenseFromType(String? type, double signedAmount) {
    if (type != null && type.isNotEmpty) {
      final upper = type.toUpperCase();
      if (upper.contains('SAIDA') ||
          upper.contains('SAÍDA') ||
          upper.contains('DEBIT') ||
          upper.contains('DÉBITO') ||
          upper.contains('PAGAMENTO') ||
          upper.contains('DESPESA')) {
        return true;
      }
      if (upper.contains('ENTRADA') ||
          upper.contains('CREDIT') ||
          upper.contains('CRÉDITO') ||
          upper.contains('RECEITA')) {
        return false;
      }
    }
    return signedAmount < 0;
  }

  static String _cleanDescription(String value) {
    return value
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^\s+|\s+$'), '')
        .trim();
  }
}
