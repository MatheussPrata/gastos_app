import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../transactions/models/transaction_models.dart';
import '../models/import_models.dart';
import 'installment_description_parser.dart';

/// Parser de faturas de cartão de crédito e extratos bancários em PDF
/// (Mercado Pago, Nubank, Inter, Itaú, Bradesco, Santander, C6, BB, Caixa, etc.).
class PdfStatementParserService {
  /// Tamanho máximo permitido para arquivos PDF (10 MB).
  static const int maxFileSizeBytes = 10 * 1024 * 1024; // 10 MB

  static final RegExp _fullDatePattern = RegExp(r'\b(\d{2})/(\d{2})/(\d{4})\b');

  // dd/MM ou dd/MM/yyyy
  static final RegExp _lineStartDatePatternSlash =
      RegExp(r'^(\d{2})/(\d{2})(?:/(\d{4}))?(?:\s+|$)');
  // dd-MM ou dd-MM-yyyy
  static final RegExp _lineStartDatePatternDash =
      RegExp(r'^(\d{2})-(\d{2})(?:-(\d{4}))?(?:\s+|$)');
  // dd MMM ou dd MMM yyyy (meses abreviados PT de 3 letras)
  static final RegExp _lineStartDatePatternMonthAbbr =
      RegExp(r'^(\d{1,2})\s+([A-Z]{3})(?:\s+(\d{4}))?(?:\s+|$)', caseSensitive: false);

  // Cabeçalhos de bloco de data: "10 JANEIRO DE 2026", "10 DE JANEIRO DE 2026",
  // "2 de Janeiro de 2025", "05 MAI 2025"
  static final RegExp _blockDateHeaderPattern = RegExp(
    r'^(\d{1,2})\s+(?:DE\s+)?([A-ZÇÂÊÎÔÛÃÕÁÉÍÓÚÀ]+)\s+(?:DE\s+)?(\d{4})$',
    caseSensitive: false,
  );
  static final RegExp _blockDateHeaderAbbrPattern = RegExp(
    r'^(\d{1,2})\s+([A-Z]{3})\s+(\d{4})$',
    caseSensitive: false,
  );

  // Valores monetários com sinal prefixo/sufixo.
  // Ex: -R$ 50,00 | R$ -50,00 | - 50,00 | + 1.200,00 | +R$ 1.200,00 |
  //     R$ +1.200,00 | 120,40 D | 350,00 C | 120,40- | 350,00+
  static final RegExp _currencyPattern = RegExp(
    r'([+-]?)\s*(?:R\$\s*)?([+-]?)(\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2})\s*([DC+-]?)',
    caseSensitive: false,
  );
  static final RegExp _trailingValuePattern = RegExp(
    r'([+-]?)\s*(?:R\$\s*)?([+-]?)(\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2})\s*([DC+-]?)\s*$',
    caseSensitive: false,
  );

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
    'banco c6': 'C6 Bank',
    'picpay': 'PicPay',
    'pagbank': 'PagBank',
    'pagseguro': 'PagBank',
    'xp investimentos': 'XP',
    'btg pactual': 'BTG',
  };

  /// Marcadores de linhas que não representam compras/lançamentos importáveis
  /// em extratos de conta E faturas de cartão.
  static const List<String> _ignoredCommonMarkers = [
    'total a pagar',
    'total da fatura',
    'total desta fatura',
    'total de lancamentos',
    'limite total',
    'limite utilizado',
    'limite disponivel',
    'limite de credito',
    'saque total',
    'saque utilizado',
    'saque disponivel',
    'consumos de ',
    'tarifas e encargos',
    'tarifa de saque',
    'multas por atraso',
    'juros do mes',
    'juros do parcelamento',
    'juros do rotativo',
    'juros e encargos',
    'compras parceladas',
    'fatura parcelada',
    'parcelamento de fatura',
    'melhor dia de compra',
    'fechamento da fatura',
    'proximo fechamento',
    'emitida em',
    'vencimento:',
    'movimentacoes na fatura',
    'resumo da fatura',
    'lancamentos futuros',
    r'valor em r$',
    'opcoes de pagamento',
    '1 + [',
    '1 + 1x',
    'saldo anterior',
    'saldo inicial',
    'saldo do dia',
    'saldo disponivel',
    'saldo atual',
    'saldo total',
    'saldo bloqueado',
    'saldo financiado',
    'total de entradas',
    'total de saidas',
    'rendimento liquido',
    'valor total disp',
    'lis (limite',
    // Movimentações internas (caixinhas, cofrinhos, reservas)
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

  /// Marcadores ignorados apenas quando o documento é identificado como
  /// fatura de cartão de crédito.
  static const List<String> _ignoredInvoiceOnlyMarkers = [
    'pagamento da fatura',
    'pagamento de fatura',
    'pagamento efetuado',
    'pagamento recebido',
    'pagamento minimo',
    'pagamentos e creditos',
  ];

  static const Map<String, int> _monthAbbreviations = {
    'jan': 1,
    'fev': 2,
    'mar': 3,
    'abr': 4,
    'mai': 5,
    'jun': 6,
    'jul': 7,
    'ago': 8,
    'set': 9,
    'out': 10,
    'nov': 11,
    'dez': 12,
  };

  static const Map<String, int> _monthNames = {
    'janeiro': 1,
    'fevereiro': 2,
    'marco': 3,
    'março': 3,
    'abril': 4,
    'maio': 5,
    'junho': 6,
    'julho': 7,
    'agosto': 8,
    'setembro': 9,
    'outubro': 10,
    'novembro': 11,
    'dezembro': 12,
  };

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

    final context = _ParserContext();
    final transactions = _parseLogicalLines(
      text,
      isCreditCardInvoice: isCreditCardInvoice,
      referenceDate: referenceDate,
      context: context,
    );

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

  /// Agrupa linhas quebradas pelo PdfTextExtractor, injeta datas de bloco
  /// quando o extrato não traz data no início de cada linha (Nubank/Inter conta)
  /// e já parseia as transações em uma única passagem para que a inferência de
  /// débito/crédito pelo saldo aconteça na ordem correta.
  static List<ImportedTransaction> _parseLogicalLines(
    String text, {
    required bool isCreditCardInvoice,
    required DateTime referenceDate,
    required _ParserContext context,
  }) {
    final rawLines = text
        .split(RegExp(r'\r?\n'))
        .map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final transactions = <ImportedTransaction>[];
    var seq = 0;

    ImportedTransaction? parseAndAppend(String line) {
      final parsed = _parseTransactionLine(
        line,
        referenceDate: referenceDate,
        isCreditCardInvoice: isCreditCardInvoice,
        sequence: seq,
        sectionSign: context.blockSectionSign,
        openingBalance: context.lastKnownBalance,
        context: context,
      );
      if (parsed != null) {
        transactions.add(parsed);
        seq++;
      }
      return parsed;
    }

    var i = 0;
    while (i < rawLines.length) {
      final line = rawLines[i];
      final normalizedLine = _normalize(line);

      // Cabeçalhos de bloco de data propagam para linhas seguintes.
      final blockDate = _parseBlockDateHeader(line);
      if (blockDate != null) {
        context.currentBlockDate = blockDate;
        context.blockSectionSign = null;
        i++;
        continue;
      }

      // Linhas de total/entrada/saída não geram transação, mas definem o sinal
      // do sub-bloco (Nubank conta).
      final sectionSign = _sectionTotalSign(normalizedLine);
      if (sectionSign != null) {
        context.blockSectionSign = sectionSign;
        i++;
        continue;
      }

      // Linhas de saldo não geram transação, mas atualizam o saldo conhecido
      // incrementalmente para as transações seguintes.
      if (_isBalanceLine(normalizedLine, line)) {
        final balance = _extractTrailingBalance(line);
        if (balance != null) {
          context.lastKnownBalance = balance;
        }
        i++;
        continue;
      }

      // Saldo inicial/anterior quebrado em 2 linhas pelo PdfTextExtractor:
      // ex: "Saldo inicial:" na linha i e "R$ 1.500,00" na linha i+1.
      if (_isBalanceLabelOnly(normalizedLine) &&
          i + 1 < rawLines.length &&
          _isStandaloneCurrencyLine(rawLines[i + 1])) {
        final balance = _extractTrailingBalance(rawLines[i + 1]);
        if (balance != null) {
          context.lastKnownBalance = balance;
        }
        i += 2;
        continue;
      }

      // Linha começa com data explícita.
      if (_hasLineStartDate(line)) {
        if (_shouldIgnoreLine(normalizedLine, isCreditCardInvoice)) {
          i++;
          continue;
        }

        final hasValue = _hasTrailingValue(line);
        if (hasValue) {
          // Em extratos de conta, se a linha já tem 1 valor e a próxima linha
          // for apenas o saldo isolado quebrado pelo extrator, anexa o saldo.
          if (!isCreditCardInvoice &&
              _extractCurrencyTokens(line).length == 1 &&
              i + 1 < rawLines.length &&
              _isStandaloneCurrencyLine(rawLines[i + 1])) {
            parseAndAppend('$line ${rawLines[i + 1]}');
            i += 2;
            continue;
          }
          parseAndAppend(line);
          i++;
          continue;
        }

        // Agrupa até 5 linhas seguintes quebradas pelo extrator.
        final combined = StringBuffer(line);
        var j = i + 1;
        var foundValue = false;
        while (j < rawLines.length && j <= i + 5) {
          final next = rawLines[j];
          if (_hasLineStartDate(next)) break;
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
          if (_hasTrailingValue(next)) {
            foundValue = true;
            // Em extratos de conta, se a linha seguinte for apenas o saldo
            // isolado (ex: Valor numa linha, Saldo na linha seguinte), inclui.
            if (!isCreditCardInvoice &&
                j < rawLines.length &&
                _isStandaloneCurrencyLine(rawLines[j])) {
              combined
                ..write(' ')
                ..write(rawLines[j]);
              j++;
            }
            break;
          }
        }

        if (foundValue) {
          parseAndAppend(combined.toString());
          i = j;
        } else {
          i++;
        }
        continue;
      }

      // Linha sem data no início, mas dentro de um bloco com data.
      // Requer descrição + valor monetário no final.
      if (context.currentBlockDate != null &&
          _hasTrailingValue(line) &&
          !_isTableHeader(line) &&
          !_isBalanceLine(normalizedLine, line) &&
          !_shouldIgnoreLine(normalizedLine, isCreditCardInvoice)) {
        final datePrefix =
            '${_twoDigits(context.currentBlockDate!.day)}/${_twoDigits(context.currentBlockDate!.month)}/${context.currentBlockDate!.year}';
        parseAndAppend('$datePrefix $line');
      }

      i++;
    }

    return transactions;
  }

  static ImportedTransaction? _parseTransactionLine(
    String line, {
    required DateTime referenceDate,
    required bool isCreditCardInvoice,
    required int sequence,
    required int? sectionSign,
    required double? openingBalance,
    required _ParserContext context,
  }) {
    final normalizedLine = _normalize(line);

    if (_shouldIgnoreLine(normalizedLine, isCreditCardInvoice)) return null;
    if (normalizedLine == 'saldo' ||
        normalizedLine == 'total' ||
        normalizedLine.startsWith('total ') ||
        normalizedLine.startsWith('saldo ')) {
      return null;
    }

    final dateMatch = _firstLineStartDateMatch(line);
    if (dateMatch == null) return null;

    final day = int.tryParse(dateMatch.group(1)!);
    final month = _parseMonth(dateMatch.group(2)!);
    final explicitYear =
        dateMatch.group(3) != null ? int.tryParse(dateMatch.group(3)!) : null;
    if (day == null || day < 1 || day > 31 || month < 1 || month > 12) {
      return null;
    }

    final restAfterDate = line.substring(dateMatch.end).trim();
    if (restAfterDate.isEmpty) return null;

    // Extrai valores monetários.
    final tokens = _extractCurrencyTokens(restAfterDate);
    if (tokens.isEmpty) return null;

    // Em extratos de conta com dois valores no final, penúltimo = valor da
    // transação, último = saldo resultante.
    final hasTwoValueBalancePair =
        !isCreditCardInvoice && tokens.length >= 2;
    final valueToken =
        hasTwoValueBalancePair ? tokens[tokens.length - 2] : tokens.last;
    final balanceToken = hasTwoValueBalancePair ? tokens.last : null;

    final amount = _parseBrlAmount(valueToken.numeric);
    if (amount == null || amount <= 0) return null;

    var rawDescription = restAfterDate.substring(0, valueToken.start).trim();
    if (rawDescription.isEmpty || rawDescription.length < 2) return null;

    // Limpa documento/ID numérico solto no final da descrição em extratos de conta.
    if (!isCreditCardInvoice) {
      rawDescription = _cleanTrailingDocId(rawDescription);
    }

    final normalizedDesc = _normalize(rawDescription);
    if (normalizedDesc == 'total' ||
        normalizedDesc.startsWith('total ') ||
        normalizedDesc == 'saldo' ||
        normalizedDesc.startsWith('saldo ')) {
      return null;
    }
    if (_shouldIgnoreLine(normalizedDesc, isCreditCardInvoice)) return null;

    // Ignora linhas onde sobrou apenas número/parcela sem nome de estabelecimento.
    if (_installmentOnlyPattern.hasMatch(rawDescription)) return null;

    // Resolve ano da data quando o PDF traz apenas dia/mês.
    final year = explicitYear ?? _resolveYear(month, referenceDate);
    var parsedDate = _safeDate(year, month, day);

    // Extrai parcelamento (ex.: "PARAISO DAS CAMAS Parcela 4 de 12").
    final installment = InstallmentDescriptionParser.parse(rawDescription);

    // Em faturas de cartão, a data impressa numa compra parcelada é a data
    // original. Ajustamos para a data da parcela atual.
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

    // Determina sinal e natureza da transação.
    final isNegative = _isNegativeToken(valueToken);
    final bool isExpense;
    if (isCreditCardInvoice) {
      isExpense = !isNegative;
    } else {
      if (isNegative) {
        isExpense = true;
      } else if (valueToken.hasExplicitSign) {
        isExpense = false;
      } else if (sectionSign != null) {
        // Sub-bloco Nubank: entradas = receita, saídas = despesa.
        isExpense = sectionSign < 0;
      } else if (balanceToken != null && openingBalance != null) {
        // Inferência pelo saldo resultante.
        final newBalance = _parseBrlAmount(balanceToken.numeric);
        if (newBalance != null &&
            (newBalance - openingBalance).abs() > 0.005) {
          isExpense = newBalance < openingBalance;
        } else {
          isExpense = _inferExpenseFromDescription(normalizedDesc) ?? false;
        }
      } else {
        // Sem sinal negativo explícito em extrato de conta: analisa a descrição
        // e, na ausência de indício de saída, assume entrada (valor positivo).
        isExpense = _inferExpenseFromDescription(normalizedDesc) ?? false;
      }
    }

    // Atualiza saldo conhecido quando há saldo resultante na linha.
    if (balanceToken != null) {
      final newBalance = _parseBrlAmount(balanceToken.numeric);
      if (newBalance != null) {
        context.lastKnownBalance = newBalance;
      }
    }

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

  // ---------------------------------------------------------------------------
  // Detecção de banco / tipo de documento / datas de referência
  // ---------------------------------------------------------------------------

  static String? _detectBank(String normalizedText) {
    for (final entry in _bankKeywords.entries) {
      if (normalizedText.contains(entry.key)) {
        return entry.value;
      }
    }
    return null;
  }

  static bool _isCreditCardInvoice(String normalizedText) {
    final strongAccountMarkers = [
      'extrato de conta',
      'extrato conta corrente',
      'extrato de conta corrente',
      'detalhe dos movimentos',
      'detalhe de movimentos',
      'saldo anterior',
      'saldo inicial',
      'saldo do dia',
      'saldo disponivel',
      'saldo por transacao',
      'total de entradas',
      'total de saidas',
      'relatorio de extrato',
    ];

    final hasAccountMarker = strongAccountMarkers.any(
      (m) => normalizedText.contains(m),
    );

    final isInvoiceSummary = normalizedText.contains('resumo da fatura') &&
        normalizedText.contains('total a pagar');

    if (hasAccountMarker && !isInvoiceSummary) return false;

    final invoiceMarkers = [
      'fatura',
      'cartao visa',
      'cartao mastercard',
      'cartao de credito',
      'vencimento:',
      'pagamento minimo',
      'lancamentos nacionais',
    ];
    return invoiceMarkers.any((m) => normalizedText.contains(m));
  }

  static DateTime? _detectReferenceDate(String text) {
    final preferredPatterns = [
      // dd/MM/yyyy
      RegExp(
        r'vencimento\s*[:\-]?\s*(\d{2})/(\d{2})/(\d{4})',
        caseSensitive: false,
      ),
      RegExp(
        r'fechamento(?:\s+da\s+fatura)?\s*[:\-]?\s*(\d{2})/(\d{2})/(\d{4})',
        caseSensitive: false,
      ),
      RegExp(
        r'emitida\s+em\s*[:\-]?\s*(\d{2})/(\d{2})/(\d{4})',
        caseSensitive: false,
      ),
      // dd-MM-yyyy
      RegExp(
        r'vencimento\s*[:\-]?\s*(\d{2})-(\d{2})-(\d{4})',
        caseSensitive: false,
      ),
      RegExp(
        r'fechamento(?:\s+da\s+fatura)?\s*[:\-]?\s*(\d{2})-(\d{2})-(\d{4})',
        caseSensitive: false,
      ),
      RegExp(
        r'emitida\s+em\s*[:\-]?\s*(\d{2})-(\d{2})-(\d{4})',
        caseSensitive: false,
      ),
      // dd MMM yyyy (ex: "Vencimento: 10 FEV 2026")
      RegExp(
        r'vencimento\s*[:\-]?\s*(\d{1,2})\s+([A-Z]{3})\s+(\d{4})',
        caseSensitive: false,
      ),
      RegExp(
        r'fechamento(?:\s+da\s+fatura)?\s*[:\-]?\s*(\d{1,2})\s+([A-Z]{3})\s+(\d{4})',
        caseSensitive: false,
      ),
      RegExp(
        r'emitida\s+em\s*[:\-]?\s*(\d{1,2})\s+([A-Z]{3})\s+(\d{4})',
        caseSensitive: false,
      ),
      // Período: 01-12-2025 a 31-12-2025
      RegExp(
        r'periodo\s*[:\-]?\s*(\d{2})-(\d{2})-(\d{4})\s+a\s+(\d{2})-(\d{2})-(\d{4})',
        caseSensitive: false,
      ),
      RegExp(
        r'periodo\s*[:\-]?\s*(\d{2})/(\d{2})/(\d{4})\s+a\s+(\d{2})/(\d{2})/(\d{4})',
        caseSensitive: false,
      ),
    ];

    for (final pattern in preferredPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final d = int.tryParse(match.group(1)!);
        final m = _parseMonth(match.group(2)!);
        final y = int.tryParse(match.group(3)!);
        if (d != null && m >= 1 && m <= 12 && y != null) {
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

  // ---------------------------------------------------------------------------
  // Processamento de datas
  // ---------------------------------------------------------------------------

  static bool _hasLineStartDate(String line) {
    return _lineStartDatePatternSlash.hasMatch(line) ||
        _lineStartDatePatternDash.hasMatch(line) ||
        _lineStartDatePatternMonthAbbr.hasMatch(line);
  }

  static RegExpMatch? _firstLineStartDateMatch(String line) {
    return _lineStartDatePatternSlash.firstMatch(line) ??
        _lineStartDatePatternDash.firstMatch(line) ??
        _lineStartDatePatternMonthAbbr.firstMatch(line);
  }

  static DateTime? _parseBlockDateHeader(String line) {
    // Formato abreviado: "05 MAI 2025"
    final abbr = _blockDateHeaderAbbrPattern.firstMatch(line);
    if (abbr != null) {
      final day = int.tryParse(abbr.group(1)!);
      final month = _parseMonth(abbr.group(2)!);
      final year = int.tryParse(abbr.group(3)!);
      if (day != null && month >= 1 && month <= 12 && year != null) {
        return _safeDate(year, month, day);
      }
    }

    // Formato por extenso: "10 JANEIRO DE 2026" / "10 DE JANEIRO DE 2026"
    final ext = _blockDateHeaderPattern.firstMatch(line);
    if (ext != null) {
      final day = int.tryParse(ext.group(1)!);
      final month = _parseMonth(ext.group(2)!);
      final year = int.tryParse(ext.group(3)!);
      if (day != null && month >= 1 && month <= 12 && year != null) {
        return _safeDate(year, month, day);
      }
    }

    return null;
  }

  static int _parseMonth(String raw) {
    final lower = raw.toLowerCase();
    if (_monthAbbreviations.containsKey(lower)) {
      return _monthAbbreviations[lower]!;
    }
    if (_monthNames.containsKey(lower)) {
      return _monthNames[lower]!;
    }
    return int.tryParse(lower) ?? 0;
  }

  static int _resolveYear(int purchaseMonth, DateTime referenceDate) {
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

  static String _twoDigits(int n) => n.toString().padLeft(2, '0');

  // ---------------------------------------------------------------------------
  // Valores monetários
  // ---------------------------------------------------------------------------

  static bool _hasTrailingValue(String line) {
    return _currencyPattern.hasMatch(line) || _trailingValuePattern.hasMatch(line);
  }

  static final RegExp _thousandSeparatorPattern = RegExp(r'\.');

  static double? _parseBrlAmount(String raw) {
    final cleaned = raw.trim().replaceAll(_thousandSeparatorPattern, '').replaceAll(',', '.');
    return double.tryParse(cleaned);
  }

  static List<_CurrencyToken> _extractCurrencyTokens(String text) {
    // Normaliza sinais Unicode (minus U+2212, en-dash U+2013, em-dash U+2014)
    // mantendo exatamente o mesmo comprimento de string para preservar índices.
    final normalizedSigns = text
        .replaceAll('\u2212', '-')
        .replaceAll('\u2013', '-')
        .replaceAll('\u2014', '-');
    final matches = _currencyPattern.allMatches(normalizedSigns).toList();
    if (matches.isEmpty) return [];

    final tokens = <_CurrencyToken>[];
    for (final m in matches) {
      final raw = m.group(0)!;
      final numeric = m.group(3)!;
      final prefixSign = (m.group(1) ?? '').trim();
      final innerSign = (m.group(2) ?? '').trim();
      final suffixSign = (m.group(4) ?? '').trim().toUpperCase();

      final isNegative = prefixSign == '-' ||
          innerSign == '-' ||
          suffixSign == '-' ||
          suffixSign == 'D';
      final isPositive = prefixSign == '+' ||
          innerSign == '+' ||
          suffixSign == '+' ||
          suffixSign == 'C';

      tokens.add(
        _CurrencyToken(
          raw: raw,
          numeric: numeric,
          start: m.start,
          end: m.end,
          isNegative: isNegative,
          hasExplicitSign: isNegative || isPositive,
        ),
      );
    }
    return tokens;
  }

  static bool _isNegativeToken(_CurrencyToken token) {
    return token.isNegative;
  }

  /// Infere se uma transação de extrato de conta é saída (true) ou entrada
  /// (false) a partir da descrição normalizada quando não há sinal explícito.
  static bool? _inferExpenseFromDescription(String normalizedDesc) {
    const incomeKeywords = [
      'pix recebido',
      'transferencia pix recebida',
      'transferencia recebida',
      'ted recebida',
      'doc recebido',
      'recebido',
      'recebida',
      'recebimento',
      'deposito',
      'salario',
      'rendimento',
      'estorno',
      'reembolso',
      'cashback',
      'devolucao',
      'credito em conta',
      'liberacao de dinheiro',
      'adicao de dinheiro',
      'dinheiro recebido',
      'venda',
      'inss',
      'dividendo',
      'provento',
    ];
    for (final kw in incomeKeywords) {
      if (normalizedDesc.contains(kw)) return false;
    }

    const expenseKeywords = [
      'pix enviado',
      'transferencia pix enviada',
      'transferencia enviada',
      'ted enviada',
      'doc enviado',
      'enviado',
      'enviada',
      'pagamento',
      'pagto',
      'compra',
      'debito',
      'saque',
      'tarifa',
      'taxa',
      'iof',
      'juros',
      'multa',
      'anuidade',
      'boleto',
      'fatura',
      'recarga',
      'envio de dinheiro',
      'cobranca',
    ];
    for (final kw in expenseKeywords) {
      if (normalizedDesc.contains(kw)) return true;
    }

    return null;
  }

  static bool _isBalanceLabelOnly(String normalizedLine) {
    final cleaned = normalizedLine.replaceAll(':', '').trim();
    return cleaned == 'saldo inicial' ||
        cleaned == 'saldo anterior' ||
        cleaned == 'saldo do dia' ||
        cleaned == 'saldo disponivel inicial';
  }

  static bool _isStandaloneCurrencyLine(String line) {
    final normalizedSigns = line
        .trim()
        .replaceAll('\u2212', '-')
        .replaceAll('\u2013', '-')
        .replaceAll('\u2014', '-');
    return RegExp(
      r'^[+-]?\s*(?:R\$\s*)?[+-]?(?:\d{1,3}(?:\.\d{3})*,\d{2}|\d+,\d{2})\s*[DC+-]?$',
      caseSensitive: false,
    ).hasMatch(normalizedSigns);
  }

  // ---------------------------------------------------------------------------
  // Filtros e limpeza
  // ---------------------------------------------------------------------------

  static bool _shouldIgnoreLine(String normalizedLine, bool isCreditCardInvoice) {
    for (final marker in _ignoredCommonMarkers) {
      if (normalizedLine.contains(marker)) return true;
    }
    if (isCreditCardInvoice) {
      for (final marker in _ignoredInvoiceOnlyMarkers) {
        if (normalizedLine.contains(marker)) return true;
      }
    }
    return false;
  }

  static int? _sectionTotalSign(String normalizedLine) {
    if (normalizedLine.startsWith('total de entradas')) return 1;
    if (normalizedLine.startsWith('total de saidas')) return -1;
    return null;
  }

  static double? _extractTrailingBalance(String line) {
    final tokens = _extractCurrencyTokens(line);
    if (tokens.isEmpty) return null;
    return _parseBrlAmount(tokens.last.numeric);
  }

  static bool _isBalanceLine(String normalizedLine, String rawLine) {
    if (!normalizedLine.contains('saldo')) return false;
    return _hasTrailingValue(rawLine);
  }

  static bool _isTableHeader(String line) {
    final normalized = _normalize(line);
    return normalized.contains('valor saldo por transacao') ||
        normalized.contains('data movimentacoes valor') ||
        normalized.contains('data historico valor');
  }

  static String _cleanTrailingDocId(String description) {
    // Remove números soltos no final (4+ dígitos ou padrão "00000").
    var cleaned = description;
    final trailingId = RegExp(r'\s+(\d{4,}|0{3,})$');
    while (trailingId.hasMatch(cleaned)) {
      cleaned = cleaned.replaceFirst(trailingId, '').trim();
    }
    return cleaned;
  }

  // ---------------------------------------------------------------------------
  // Utilitários
  // ---------------------------------------------------------------------------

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
        .replaceAll('ç', 'c')
        .replaceAll(r'\', '')
        .replaceAll(r'\$', 's');
  }
}

/// Contexto mutável mantido durante o parsing de um extrato/fatura.
class _ParserContext {
  DateTime? currentBlockDate;
  int? blockSectionSign;
  double? lastKnownBalance;
}

/// Representa um token monetário encontrado em uma linha.
class _CurrencyToken {
  const _CurrencyToken({
    required this.raw,
    required this.numeric,
    required this.start,
    required this.end,
    required this.isNegative,
    required this.hasExplicitSign,
  });

  final String raw;
  final String numeric;
  final int start;
  final int end;
  final bool isNegative;
  final bool hasExplicitSign;
}
