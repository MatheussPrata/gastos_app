import 'dart:typed_data';

import 'package:gastos_app/features/imports/models/import_models.dart';
import 'package:gastos_app/features/imports/services/installment_description_parser.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Parser de faturas de cartão de crédito e extratos bancários em PDF
/// (Mercado Pago, Nubank, Inter, Itaú, Bradesco, Santander, C6, BB, Caixa, etc.).
class PdfStatementParserService {
  static const int maxFileSizeBytes = 10 * 1024 * 1024; // 10 MB

  static final RegExp _fullDatePattern = RegExp(r'\b(\d{2})/(\d{2})/(\d{4})\b');
  static final RegExp _lineStartDatePattern =
      RegExp(r'^(\d{2})/(\d{2})(?:/(\d{4}))?(?:\s+|$)');
  static final RegExp _currencyPattern =
      RegExp(r'(-?)\s*R\$\s*(\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2})');
  static final RegExp _trailingValuePattern =
      RegExp(r'(-?)\s*(?:R\$\s*)?(\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2})\s*$');
  static final RegExp _installmentOnlyPattern = RegExp(
    r'^(?:parcela\s+)?(\d{1,2})\s*(?:/|de)\s*(\d{1,2})$',
    caseSensitive: false,
  );

  static const Map<String, String> _bankKeywords = {
    'mercado pago': 'Mercado Pago',
    'mercadopago': 'Mercado Pago',
    'nubank': 'Nubank',
    'nu pagamentos': 'Nubank',
    'banco inter': 'Inter',
    'intermedium': 'Inter',
    'itaú': 'Itaú',
    'itau': 'Itaú',
    'itaucard': 'Itaú',
    'bradesco': 'Bradesco',
    'santander': 'Santander',
    'banco do brasil': 'Banco do Brasil',
    'ourocard': 'Banco do Brasil',
    'caixa econômica': 'Caixa',
    'caixa economica': 'Caixa',
    'c6 bank': 'C6 Bank',
    'c6bank': 'C6 Bank',
    'picpay': 'PicPay',
    'pagbank': 'PagBank',
    'xp investimentos': 'XP',
    'btg pactual': 'BTG',
  };

  /// Marcadores de linhas que não representam compras/lançamentos importáveis.
  static const List<String> _ignoredLineMarkers = [
    'pagamento da fatura',
    'pagamento de fatura',
    'pagamento efetuado',
    'pagamento recebido',
    'pagamento minimo',
    'pagamento mínimo',
    'pagamentos e creditos',
    'pagamentos e créditos',
    'total a pagar',
    'total da fatura',
    'limite total',
    'limite utilizado',
    'limite disponivel',
    'limite disponível',
    'saque total',
    'saque utilizado',
    'saque disponivel',
    'saque disponível',
    'consumos de ',
    'tarifas e encargos',
    'tarifa de saque',
    'multas por atraso',
    'juros do mes',
    'juros do mês',
    'juros do parcelamento',
    'juros do rotativo',
    'juros e encargos',
    'compras parceladas',
    'fatura parcelada',
    'parcelamento de fatura',
    'melhor dia de compra',
    'fechamento da fatura',
    'proximo fechamento',
    'próximo fechamento',
    'emitida em',
    'vencimento:',
    'movimentacoes na fatura',
    'movimentações na fatura',
    'resumo da fatura',
    'lancamentos futuros',
    'lançamentos futuros',
    r'valor em r$',
    'opcoes de pagamento',
    'opções de pagamento',
    '1 + [',
    '1 + 1',
  ];

  /// Extrai todo o texto de um PDF a partir dos seus bytes.
  static String extractText(Uint8List bytes) {
    if (bytes.isEmpty) return '';
    if (bytes.length > maxFileSizeBytes) {
      throw const FormatException('Arquivo PDF excede o limite de 10 MB.');
    }

    PdfDocument? document;
    try {
      document = PdfDocument(inputBytes: bytes);
      final extractor = PdfTextExtractor(document);
      final buffer = StringBuffer();
      for (var i = 0; i < document.pages.count; i++) {
        final pageText = extractor.extractText(
          startPageIndex: i,
          endPageIndex: i,
        );
        if (pageText.trim().isNotEmpty) {
          buffer.writeln(pageText);
        }
      }
      return buffer.toString();
    } finally {
      document?.dispose();
    }
  }

  /// Faz o parse completo de um arquivo PDF de fatura/extrato.
  static StatementImportResult parse(Uint8List bytes, String fileName) {
    if (bytes.length > maxFileSizeBytes) {
      return StatementImportResult(
        fileName: fileName,
        fileType: 'pdf',
        warnings: const ['Arquivo PDF excede o limite de 10 MB.'],
      );
    }

    try {
      final text = extractText(bytes);
      return parseText(text, fileName);
    } catch (e) {
      return StatementImportResult(
        fileName: fileName,
        fileType: 'pdf',
        warnings: ['Não foi possível ler o PDF: $e'],
      );
    }
  }

  /// Faz o parse a partir do texto extraído de um PDF de fatura/extrato.
  static StatementImportResult parseText(String text, String fileName) {
    final normalizedFull = _normalize(text);
    final detectedBank = _detectBank(normalizedFull);
    final referenceDate = _detectReferenceDate(text) ?? DateTime.now();
    final isCreditCardInvoice = _isCreditCardInvoice(normalizedFull);
    final warnings = <String>[];

    if (text.trim().isEmpty) {
      return StatementImportResult(
        fileName: fileName,
        fileType: 'pdf',
        detectedBank: detectedBank,
        warnings: const [
          'Nenhum texto encontrado no PDF. PDFs escaneados como imagem ainda não são suportados.',
        ],
      );
    }

    final logicalLines = _buildLogicalLines(text);
    final transactions = <ImportedTransaction>[];
    var seq = 0;

    for (final line in logicalLines) {
      final parsed = _parseTransactionLine(
        line,
        referenceDate: referenceDate,
        isCreditCardInvoice: isCreditCardInvoice,
        sequence: seq,
      );
      if (parsed != null) {
        transactions.add(parsed);
        seq++;
      }
    }

    if (transactions.isEmpty) {
      warnings.add(
        'Nenhum lançamento de fatura ou extrato foi identificado neste PDF.',
      );
    }

    return StatementImportResult(
      fileName: fileName,
      fileType: 'pdf',
      detectedBank: detectedBank,
      transactions: transactions,
      warnings: warnings,
    );
  }

  /// Agrupa linhas quebradas pelo PdfTextExtractor em linhas lógicas
  /// começando por uma data `dd/MM` (ou `dd/MM/yyyy`) e terminando em um valor.
  static List<String> _buildLogicalLines(String text) {
    final rawLines = text
        .split(RegExp(r'\r?\n'))
        .map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final logical = <String>[];
    var i = 0;

    while (i < rawLines.length) {
      final line = rawLines[i];
      if (!_lineStartDatePattern.hasMatch(line)) {
        i++;
        continue;
      }

      // Caso 1: a própria linha já contém data + descrição + valor.
      if (_currencyPattern.hasMatch(line) ||
          (_trailingValuePattern.hasMatch(line) &&
              line.split(' ').length >= 3)) {
        logical.add(line);
        i++;
        continue;
      }

      // Caso 2: PdfTextExtractor quebrou data, descrição, parcela e valor em
      // linhas consecutivas. Agrupa até encontrar o valor monetário (máx 4 linhas).
      final combined = StringBuffer(line);
      var j = i + 1;
      var foundValue = false;
      while (j < rawLines.length && j <= i + 4) {
        final next = rawLines[j];
        if (_lineStartDatePattern.hasMatch(next)) break;
        final normNext = _normalize(next);
        if (normNext == 'total' ||
            normNext.startsWith('total ') ||
            normNext.startsWith('cartao ') ||
            normNext.startsWith('cartão ')) {
          break;
        }
        combined
          ..write(' ')
          ..write(next);
        j++;
        if (_currencyPattern.hasMatch(next) ||
            _trailingValuePattern.hasMatch(next)) {
          foundValue = true;
          break;
        }
      }

      if (foundValue) {
        logical.add(combined.toString());
        i = j;
      } else {
        i++;
      }
    }

    return logical;
  }

  static ImportedTransaction? _parseTransactionLine(
    String line, {
    required DateTime referenceDate,
    required bool isCreditCardInvoice,
    required int sequence,
  }) {
    final normalizedLine = _normalize(line);

    // Ignora cabeçalhos, totais, pagamentos de fatura e ofertas de parcelamento.
    if (normalizedLine == 'total' || normalizedLine.startsWith('total ')) {
      return null;
    }
    for (final marker in _ignoredLineMarkers) {
      if (normalizedLine.contains(marker)) return null;
    }

    final dateMatch = _lineStartDatePattern.firstMatch(line);
    if (dateMatch == null) return null;

    final day = int.tryParse(dateMatch.group(1)!);
    final month = int.tryParse(dateMatch.group(2)!);
    final explicitYear =
        dateMatch.group(3) != null ? int.tryParse(dateMatch.group(3)!) : null;
    if (day == null || month == null || day < 1 || day > 31 || month < 1 || month > 12) {
      return null;
    }

    final restAfterDate = line.substring(dateMatch.end).trim();
    if (restAfterDate.isEmpty) return null;

    // Extrai o último valor monetário da linha.
    final currencyMatches = _currencyPattern.allMatches(restAfterDate).toList();
    RegExpMatch? valueMatch;
    if (currencyMatches.isNotEmpty) {
      valueMatch = currencyMatches.last;
    } else {
      valueMatch = _trailingValuePattern.firstMatch(restAfterDate);
    }
    if (valueMatch == null) return null;

    final isNegativeSign = (valueMatch.group(1) ?? '').trim() == '-';
    final amount = _parseBrlAmount(valueMatch.group(2)!);
    if (amount == null || amount <= 0) return null;

    final rawDescription = restAfterDate.substring(0, valueMatch.start).trim();
    if (rawDescription.isEmpty || rawDescription.length < 2) return null;

    // Ignora linhas onde sobrou apenas número/parcela sem nome de estabelecimento.
    if (_installmentOnlyPattern.hasMatch(rawDescription)) return null;

    // Ignora descrições ignoráveis após remover a data.
    final normalizedDesc = _normalize(rawDescription);
    if (normalizedDesc == 'total' || normalizedDesc.startsWith('total ')) {
      return null;
    }
    for (final marker in _ignoredLineMarkers) {
      if (normalizedDesc.contains(marker)) return null;
    }

    // Resolve ano da data quando o PDF traz apenas dd/MM.
    final year = explicitYear ?? _resolveYear(month, referenceDate);
    var parsedDate = _safeDate(year, month, day);

    // Extrai parcelamento (ex.: "PARAISO DAS CAMAS Parcela 4 de 12").
    final installment = InstallmentDescriptionParser.parse(rawDescription);

    // Em faturas de cartão (como Mercado Pago), a data impressa na linha de
    // uma compra parcelada (ex.: 20/07 para Parcela 4 de 12 na fatura de
    // novembro) é a data original da compra (Parcela 1). Ajustamos para a data
    // da parcela atual para que a expansão 1..N mantenha a Parcela 1 em 20/07
    // e a Parcela 4 na fatura atual!
    if (installment.hasInstallment &&
        installment.currentInstallment! > 1 &&
        isCreditCardInvoice) {
      final monthsDiff = (referenceDate.year - parsedDate.year) * 12 +
          (referenceDate.month - parsedDate.month);
      final expectedMinMonths = installment.currentInstallment! - 1;
      if (monthsDiff >= expectedMinMonths &&
          monthsDiff <= expectedMinMonths + 2) {
        parsedDate = _addMonths(parsedDate, installment.currentInstallment! - 1);
      }
    }

    // Em fatura de cartão, valores positivos são despesas e negativos são estornos/créditos.
    final isExpense = isCreditCardInvoice ? !isNegativeSign : isNegativeSign;

    return ImportedTransaction(
      id: 'pdf-$sequence-${parsedDate.millisecondsSinceEpoch}',
      date: parsedDate,
      amount: amount,
      isExpense: isExpense,
      rawDescription: rawDescription,
      description: installment.baseDescription,
      currentInstallment: installment.currentInstallment,
      totalInstallments: installment.totalInstallments,
      expandInstallments: installment.hasInstallment,
      paymentMethod: isCreditCardInvoice ? PaymentMethods.creditCard : '',
    );
  }

  static String? _detectBank(String normalizedText) {
    for (final entry in _bankKeywords.entries) {
      if (normalizedText.contains(entry.key)) {
        return entry.value;
      }
    }
    return null;
  }

  static bool _isCreditCardInvoice(String normalizedText) {
    return normalizedText.contains('fatura') ||
        normalizedText.contains('cartao visa') ||
        normalizedText.contains('cartao mastercard') ||
        normalizedText.contains('cartao de credito') ||
        normalizedText.contains('cartão de crédito') ||
        normalizedText.contains('vencimento:') ||
        normalizedText.contains('pagamento minimo') ||
        normalizedText.contains('pagamento mínimo');
  }

  static DateTime? _detectReferenceDate(String text) {
    final preferredPatterns = [
      RegExp(r'vencimento\s*[:\-]?\s*(\d{2})/(\d{2})/(\d{4})',
          caseSensitive: false),
      RegExp(r'fechamento(?:\s+da\s+fatura)?\s*[:\-]?\s*(\d{2})/(\d{2})/(\d{4})',
          caseSensitive: false),
      RegExp(r'emitida\s+em\s*[:\-]?\s*(\d{2})/(\d{2})/(\d{4})',
          caseSensitive: false),
    ];

    for (final pattern in preferredPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final d = int.tryParse(match.group(1)!);
        final m = int.tryParse(match.group(2)!);
        final y = int.tryParse(match.group(3)!);
        if (d != null && m != null && y != null && m >= 1 && m <= 12) {
          return _safeDate(y, m, d);
        }
      }
    }

    final fallback = _fullDatePattern.firstMatch(text);
    if (fallback != null) {
      final d = int.tryParse(fallback.group(1)!);
      final m = int.tryParse(fallback.group(2)!);
      final y = int.tryParse(fallback.group(3)!);
      if (d != null && m != null && y != null && m >= 1 && m <= 12) {
        return _safeDate(y, m, d);
      }
    }
    return null;
  }

  static int _resolveYear(int purchaseMonth, DateTime referenceDate) {
    // Se a compra tem mês maior que o mês de referência da fatura
    // (ex.: compra em 12/2025 numa fatura de 01/2026), pertence ao ano anterior.
    if (purchaseMonth > referenceDate.month) {
      return referenceDate.year - 1;
    }
    return referenceDate.year;
  }

  static DateTime _safeDate(int year, int month, int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day.clamp(1, lastDay));
  }

  static DateTime _addMonths(DateTime date, int monthsToAdd) {
    final totalMonths = (date.year * 12 + (date.month - 1)) + monthsToAdd;
    final newYear = totalMonths ~/ 12;
    final newMonth = (totalMonths % 12) + 1;
    final lastDay = DateTime(newYear, newMonth + 1, 0).day;
    return DateTime(newYear, newMonth, date.day.clamp(1, lastDay));
  }

  static double? _parseBrlAmount(String raw) {
    final cleaned = raw.trim().replaceAll('.', '').replaceAll(',', '.');
    return double.tryParse(cleaned);
  }

  static String _normalize(String text) {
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
        .replaceAll('ç', 'c');
  }
}
