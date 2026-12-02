import 'dart:convert';
import 'dart:typed_data';

import 'package:kuanto_app/features/imports/models/import_models.dart';
import 'package:kuanto_app/features/imports/services/installment_description_parser.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';

/// Pure-Dart CSV statement parser supporting common Brazilian banks.
///
/// Auto-detects delimiter, encoding and layout. Supports both BRL and USD
/// number formats and several date formats used by Brazilian banks and
/// international exports.
class CsvParserService {
  CsvParserService._();

  static const _maxSizeBytes = 10 * 1024 * 1024; // 10 MB

  // Header / data detection window.
  static const _delimiterScanLines = 20;
  static const _headerScanLines = 15;
  static const _bankScanLines = 10;

  // Column candidate keywords (already normalized).
  static const _dateColumns = [
    'data',
    'date',
    'data lancamento',
    'data movimento',
    'data transacao',
    'data da transacao',
    'dt',
    'data compra',
    'release date',
    'data de liberacao',
    'data criacao',
  ];

  static const _descriptionColumns = [
    'descricao',
    'description',
    'title',
    'estabelecimento',
    'lancamento',
    'nome',
    'detalhe',
    'historico',
    'memo',
    'transaction type',
    'tipo de operacao',
    'source id',
  ];

  static const _amountColumns = [
    'valor',
    'amount',
    'valor liquido',
    'transaction net amount',
    'net credit amount',
    'valor transacao',
    'valor da transacao',
    'valordevedor',
    'valor r',
    'valor us',
  ];

  static const _typeColumns = [
    'tipo',
    'type',
    'entrada saida',
    'natureza',
    'dc',
  ];

  static const _balanceColumns = [
    'saldo',
    'balance',
    'partial balance',
  ];

  static const _ignoredDescriptions = {
    'initial balance',
    'saldo anterior',
    'saldo inicial',
    'saldo final',
    'saldo do dia',
  };

  static const _ignoredDescriptionSubstrings = [
    'caixinha',
    'cofrinho',
    'porquinho',
    'dinheiro retirado',
    'dinheiro guardado',
    'guardar dinheiro',
    'dinheiro reservado',
    'retirado da reserva',
    'retirada da reserva',
    'retirado de reserva',
    'retirada de reserva',
    'adicionado a reserva',
    'aplicacao em reserva',
    'resgate de reserva',
    'resgate da reserva',
    'reserva mercado pago',
    'resgate rdb',
    'aplicacao rdb',
  ];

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

    final headerIndex = _findHeaderIndex(rows);
    final header = rows[headerIndex]
        .map(_normalizeHeader)
        .toList(growable: false);
    final dataRows = rows.skip(headerIndex + 1).toList(growable: false);

    if (dataRows.isEmpty) {
      return StatementImportResult(
        fileName: fileName,
        fileType: 'csv',
        warnings: const ['Arquivo CSV não contém dados suficientes.'],
      );
    }

    final detectedBank = _detectBank(rows, fileName);
    final isCreditCardInvoice = _isCreditCardInvoice(header, fileName, rows);
    // Fatura Nubank exportada pelo app (date/category/title/amount) usa valores
    // positivos para despesas e negativos para créditos/pagamentos.
    final invoicePositiveIsExpense = isCreditCardInvoice &&
        _findExactColumnIndex(header, 'category') != null &&
        _findExactColumnIndex(header, 'title') != null;

    final dateIndex = _findColumnIndex(header, _dateColumns);
    final descIndex = _findColumnIndex(header, _descriptionColumns);
    final amountIndex = _findColumnIndex(header, _amountColumns);
    final typeIndex = _findColumnIndex(header, _typeColumns);
    final balanceIndex = _findColumnIndex(header, _balanceColumns);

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

    // Banco Inter export uses both "Histórico" and "Descrição"; combine them.
    final historyIndex = _findExactColumnIndex(header, 'historico');
    final descriptionPrimaryIndex = _findExactColumnIndex(header, 'descricao');

    final transactions = <ImportedTransaction>[];
    final warnings = <String>[];
    double? previousBalance;

    for (var i = 0; i < dataRows.length; i++) {
      final row = dataRows[i];
      if (row.length <= amountIndex) continue;

      final dateRaw = _safeGet(row, dateIndex);
      var descRaw = _safeGet(row, descIndex);
      final amountRaw = _safeGet(row, amountIndex);
      final typeRaw = typeIndex != null ? _safeGet(row, typeIndex) : null;

      if (dateRaw.isEmpty || amountRaw.isEmpty) continue;

      final date = _parseDate(dateRaw);
      if (date == null) {
        warnings.add('Linha ${i + headerIndex + 2}: data inválida "$dateRaw".');
        continue;
      }

      final amount = _parseAmount(amountRaw);
      if (amount == null) {
        warnings.add(
          'Linha ${i + headerIndex + 2}: valor inválido "$amountRaw".',
        );
        continue;
      }

      final balanceRaw = balanceIndex != null ? _safeGet(row, balanceIndex) : null;
      final balance = balanceRaw != null && balanceRaw.isNotEmpty
          ? _parseAmount(balanceRaw)
          : null;

      // Combine Inter-style historic + description when both exist and differ.
      if (historyIndex != null &&
          descriptionPrimaryIndex != null &&
          historyIndex != descriptionPrimaryIndex) {
        final historic = _safeGet(row, historyIndex);
        final primary = _safeGet(row, descriptionPrimaryIndex);
        descRaw = _combineHistoryDescription(historic, primary);
      }

      final rawDescription = _cleanDescription(descRaw);
      final normalizedDescription = _normalizeHeader(rawDescription);
      if (rawDescription.isEmpty ||
          _ignoredDescriptions.contains(normalizedDescription) ||
          _ignoredDescriptionSubstrings.any(normalizedDescription.contains)) {
        if (balance != null) {
          previousBalance = balance;
        }
        continue;
      }

      final isExpense = _isExpenseFromType(
        typeRaw,
        amount,
        isCreditCardInvoice: isCreditCardInvoice,
        invoicePositiveIsExpense: invoicePositiveIsExpense,
        previousBalance: previousBalance,
        currentBalance: balance,
      );
      if (balance != null) {
        previousBalance = balance;
      }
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
        paymentMethod: isCreditCardInvoice
            ? PaymentMethods.creditCard
            : '',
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

  /// Detects the delimiter by scanning the first [_delimiterScanLines] lines.
  ///
  /// This avoids being misled by metadata rows at the top that may contain
  /// commas in free text, because data rows usually repeat the delimiter many
  /// more times than a single header/title line.
  static String _detectDelimiter(List<String> lines) {
    final candidates = <String, int>{
      ';': 0,
      ',': 0,
      '\t': 0,
    };

    for (final line in lines.take(_delimiterScanLines)) {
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

  /// Searches the first [_headerScanLines] non-empty rows for the best header
  /// candidate: the first row that contains at least a date column, an amount
  /// column and a description/type column.
  static int _findHeaderIndex(List<List<String>> rows) {
    for (var i = 0; i < rows.length && i < _headerScanLines; i++) {
      final header = rows[i].map(_normalizeHeader).toList();
      if (_findColumnIndex(header, _dateColumns) != null &&
          _findColumnIndex(header, _amountColumns) != null &&
          (_findColumnIndex(header, _descriptionColumns) != null ||
              _findColumnIndex(header, _typeColumns) != null)) {
        return i;
      }
    }
    return 0;
  }

  static String _joinRow(List<String> row) => row.join(' ');

  static String? _detectBank(List<List<String>> rows, String fileName) {
    final sampleLines = <String>[fileName];
    sampleLines.addAll(
      rows.take(_bankScanLines).map(_joinRow),
    );
    final sample = sampleLines
        .join(' ')
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .toUpperCase();

    // Ordered to give more specific names priority over generic ones.
    if (sample.contains('MERCADO PAGO')) return 'Mercado Pago';
    if (sample.contains('NUBANK')) return 'Nubank';
    if (sample.contains('BANCO INTER') ||
        sample.contains('INTER MEDIUM') ||
        sample.contains('INTER')) return 'Inter';
    if (sample.contains('ITAÚ') || sample.contains('ITAU')) return 'Itaú';
    if (sample.contains('BRADESCO')) return 'Bradesco';
    if (sample.contains('SANTANDER')) return 'Santander';
    if (sample.contains('BANCO DO BRASIL')) return 'Banco do Brasil';
    if (sample.contains('CAIXA')) return 'Caixa';
    if (sample.contains('C6')) return 'C6 Bank';
    if (sample.contains('PICPAY')) return 'PicPay';
    if (sample.contains('PAGBANK') || sample.contains('PAGSEGURO')) {
      return 'PagBank';
    }
    if (sample.contains('BTG')) return 'BTG';
    if (sample.contains('XP')) return 'XP';

    return null;
  }

  static int? _findColumnIndex(List<String> header, List<String> candidates) {
    for (final candidate in candidates) {
      for (var i = 0; i < header.length; i++) {
        final normalizedHeader = header[i];
        if (normalizedHeader == candidate ||
            normalizedHeader.contains(candidate)) {
          return i;
        }
      }
    }
    return null;
  }

  static int? _findExactColumnIndex(List<String> header, String candidate) {
    for (var i = 0; i < header.length; i++) {
      if (header[i] == candidate) return i;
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
    if (normalized.isEmpty) return null;

    // dd/MM/yyyy or dd/MM/yyyy HH:mm(:ss)?
    final brMatch = RegExp(
      r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?$',
    ).firstMatch(normalized);
    if (brMatch != null) {
      final day = int.tryParse(brMatch.group(1)!);
      final month = int.tryParse(brMatch.group(2)!);
      final year = int.tryParse(brMatch.group(3)!);
      final hour = int.tryParse(brMatch.group(4) ?? '0') ?? 0;
      final minute = int.tryParse(brMatch.group(5) ?? '0') ?? 0;
      final second = int.tryParse(brMatch.group(6) ?? '0') ?? 0;
      if (day != null && month != null && year != null) {
        try {
          return DateTime(year, month, day, hour, minute, second);
        } catch (_) {
          return null;
        }
      }
    }

    // dd-MM-yyyy or dd-MM-yyyy HH:mm(:ss)? (Mercado Pago)
    final mpMatch = RegExp(
      r'^(\d{1,2})-(\d{1,2})-(\d{4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?$',
    ).firstMatch(normalized);
    if (mpMatch != null) {
      final day = int.tryParse(mpMatch.group(1)!);
      final month = int.tryParse(mpMatch.group(2)!);
      final year = int.tryParse(mpMatch.group(3)!);
      final hour = int.tryParse(mpMatch.group(4) ?? '0') ?? 0;
      final minute = int.tryParse(mpMatch.group(5) ?? '0') ?? 0;
      final second = int.tryParse(mpMatch.group(6) ?? '0') ?? 0;
      if (day != null && month != null && year != null) {
        try {
          return DateTime(year, month, day, hour, minute, second);
        } catch (_) {
          return null;
        }
      }
    }

    // ISO 8601: yyyy-MM-dd or yyyy-MM-ddTHH:mm:ss... or yyyy-MM-dd HH:mm:ss
    final isoMatch = RegExp(
      r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[T\s](\d{1,2}):(\d{2}):(\d{2})(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)?$',
    ).firstMatch(normalized);
    if (isoMatch != null) {
      final year = int.tryParse(isoMatch.group(1)!);
      final month = int.tryParse(isoMatch.group(2)!);
      final day = int.tryParse(isoMatch.group(3)!);
      final hour = int.tryParse(isoMatch.group(4) ?? '0') ?? 0;
      final minute = int.tryParse(isoMatch.group(5) ?? '0') ?? 0;
      final second = int.tryParse(isoMatch.group(6) ?? '0') ?? 0;
      if (year != null && month != null && day != null) {
        try {
          return DateTime(year, month, day, hour, minute, second);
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

    // Remove currency symbols and surrounding whitespace.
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

  static bool _isExpenseFromType(
    String? type,
    double signedAmount, {
    required bool isCreditCardInvoice,
    required bool invoicePositiveIsExpense,
    double? previousBalance,
    double? currentBalance,
  }) {
    if (type != null && type.isNotEmpty) {
      final upper = type.trim().toUpperCase();
      final debitTerms = {
        'D',
        'DEB',
        'DEBITO',
        'DÉBITO',
        'SAIDA',
        'SAÍDA',
        'DEBIT',
        'PAGAMENTO',
        'DESPESA',
      };
      final creditTerms = {
        'C',
        'CRED',
        'CREDITO',
        'CRÉDITO',
        'ENTRADA',
        'CREDIT',
        'RECEITA',
      };
      if (debitTerms.contains(upper)) return true;
      if (creditTerms.contains(upper)) return false;

      // Fallback for compound values such as "Débito automático".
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

    // If the amount is unsigned/non-negative and a balance column is present,
    // infer expense vs income from balance movement.
    if (signedAmount >= 0 &&
        previousBalance != null &&
        currentBalance != null) {
      return currentBalance < previousBalance;
    }

    // Fatura Nubank exportada pelo app (date/category/title/amount) usa
    // valores positivos para despesas e negativos para créditos/pagamentos.
    if (invoicePositiveIsExpense) {
      return signedAmount >= 0;
    }

    return signedAmount < 0;
  }

  static bool _isCreditCardInvoice(
    List<String> header,
    String fileName,
    List<List<String>> rows,
  ) {
    // Header-based detection: date + title + amount (Nubank invoice layout).
    final hasDate = _findColumnIndex(header, _dateColumns) != null;
    final hasTitle = _findExactColumnIndex(header, 'title') != null;
    final hasAmount = _findColumnIndex(header, _amountColumns) != null;
    if (hasDate && hasTitle && hasAmount) return true;

    // Filename / sample based detection.
    final sample =
        '$fileName ${rows.take(_bankScanLines).map(_joinRow).join(' ')}'
            .toLowerCase();
    final invoiceMarkers = ['fatura', 'cartao', 'cartão', 'credit'];
    return invoiceMarkers.any(sample.contains);
  }

  static String _combineHistoryDescription(String historic, String description) {
    final h = historic.trim();
    final d = description.trim();
    if (h.isEmpty) return d;
    if (d.isEmpty) return h;
    if (d.toUpperCase().contains(h.toUpperCase()) ||
        h.toUpperCase().contains(d.toUpperCase())) {
      return d;
    }
    return '$h - $d';
  }

  static String _cleanDescription(String value) {
    return value
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^\s+|\s+$'), '')
        .trim();
  }
}
