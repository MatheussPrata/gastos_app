import 'package:kuanto_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:uuid/uuid.dart';

/// Parser puro de notificações bancárias brasileiras e de comprovantes
/// compartilhados via ACTION_SEND.
///
/// Não depende de Flutter e pode ser testado unitariamente.
class BankNotificationParser {
  const BankNotificationParser({Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Uuid _uuid;

  static const Map<String, String> _bankNames = {
    'com.nu.production': 'Nubank',
    'br.com.intermedium': 'Inter',
    'com.itau': 'Itaú',
    'com.itau.pers': 'Itaú',
    'com.itaucard.activity': 'Itaú',
    'com.bradesco': 'Bradesco',
    'com.bradesco.cartoes': 'Bradesco',
    'com.santander.app': 'Santander',
    'br.com.santander.way': 'Santander',
    'br.com.bb.android': 'Banco do Brasil',
    'br.com.bb.ourocard': 'Banco do Brasil',
    'br.com.gabba.Caixa': 'Caixa',
    'com.c6bank.app': 'C6 Bank',
    'com.mercadopago.wallet': 'Mercado Pago',
    'com.picpay': 'PicPay',
    'br.com.xp.carteira': 'XP',
    'br.com.uol.ps.myaccount': 'PagBank',
    'com.btg.pactual.digital.mobile': 'BTG',
  };

  static const Map<String, String> _bankNameByKeyword = {
    'nubank': 'Nubank',
    'inter': 'Inter',
    'itaú': 'Itaú',
    'itau': 'Itaú',
    'bradesco': 'Bradesco',
    'santander': 'Santander',
    'banco do brasil': 'Banco do Brasil',
    'caixa': 'Caixa',
    'c6 bank': 'C6 Bank',
    'c6': 'C6 Bank',
    'mercado pago': 'Mercado Pago',
    'mercadopago': 'Mercado Pago',
    'picpay': 'PicPay',
    'xp': 'XP',
    'pagbank': 'PagBank',
    'btg': 'BTG',
  };

  static const List<String> _promotionalMarkers = [
    'fatura fechou',
    'parcele sua fatura',
    'limite aumentado',
    'oferta',
    'cashback disponível',
    'código de verificação',
    'token',
    'lembramos',
    'confira',
    'promoção',
    'promocao',
    'desconto exclusivo',
    'cashback disponivel',
    'codigo de verificacao',
  ];

  static const List<String> _incomeMarkers = [
    'você recebeu',
    'voce recebeu',
    'pix recebido',
    'transferência recebida',
    'transferencia recebida',
    'depósito recebido',
    'deposito recebido',
    'estorno',
    'cashback creditado',
    'recebido',
    'recebeu um pix',
    'pix recebido no valor',
  ];

  static const List<String> _expenseMarkers = [
    'compra aprovada',
    'compra no crédito',
    'compra no credito',
    'compra no débito',
    'compra no debito',
    'pix enviado',
    'você transferiu',
    'voce transferiu',
    'pagamento efetuado',
    'você gastou',
    'voce gastou',
    'passou no cartão',
    'passou no cartao',
    'compra aprov no',
    'débito realizado',
    'debito realizado',
    'você fez um pix',
    'voce fez um pix',
    'você pagou',
    'voce pagou',
    'pagamento de boleto',
    'pagamento de',
  ];

  static const Map<String, String> _paymentMethodKeywords = {
    'cartão de crédito': PaymentMethods.creditCard,
    'cartao de credito': PaymentMethods.creditCard,
    'no crédito': PaymentMethods.creditCard,
    'no credito': PaymentMethods.creditCard,
    'crédito': PaymentMethods.creditCard,
    'credito': PaymentMethods.creditCard,
    'cartão de débito': PaymentMethods.debitCard,
    'cartao de debito': PaymentMethods.debitCard,
    'no débito': PaymentMethods.debitCard,
    'no debito': PaymentMethods.debitCard,
    'débito': PaymentMethods.debitCard,
    'debito': PaymentMethods.debitCard,
    'pix': PaymentMethods.pix,
    'transferência': PaymentMethods.pix,
    'transferencia': PaymentMethods.pix,
    'transfer': PaymentMethods.pix,
    'ted': PaymentMethods.pix,
    'doc': PaymentMethods.pix,
    'boleto': PaymentMethods.boleto,
    'pagamento de boleto': PaymentMethods.boleto,
  };

  static final RegExp _currencyRegex = RegExp(
    r'R\$\s*([\d.]+(?:,\d+)?|[\d,]+(?:\.\d+)?|\d+)',
    caseSensitive: false,
  );

  static final RegExp _dateRegex = RegExp(
    r'(\d{2})[/-](\d{2})[/-](\d{4})',
  );

  /// Faz o parse de uma notificação bruta.
  /// Retorna null se for promocional ou não contiver valor monetário.
  CapturedTransaction? parse(ParsedBankNotification notification) {
    final rawText = '${notification.title} ${notification.text}';
    return _parseInternal(
      rawText: rawText,
      source: 'notification',
      packageName: notification.packageName,
      bankName: bankNameForPackage(notification.packageName),
      capturedAt: notification.capturedAt,
      transactionDate: notification.capturedAt,
      rawTitle: notification.title,
      rawTextField: notification.text,
      fingerprintSeed: '${notification.packageName}|${notification.title}|${notification.text}',
    );
  }

  /// Faz o parse de um comprovante compartilhado via Android ACTION_SEND.
  ///
  /// Se o compartilhamento for apenas imagem/PDF e não houver valor no texto,
  /// retorna um rascunho com [amount] = 0 para que o usuário complete no
  /// formulário.
  CapturedTransaction? parseSharedReceipt({
    String? subject,
    String? text,
    String? fileName,
    String? mimeType,
    DateTime? capturedAt,
  }) {
    final bestText = _join(subject, text);
    final normalized = _normalize(bestText);

    if (_isPromotional(normalized)) return null;

    final bankName = _detectBankName(bestText);
    final amount = _extractAmount(bestText);
    final hasFile = fileName?.isNotEmpty == true ||
        (mimeType?.startsWith('image/') == true) ||
        (mimeType == 'application/pdf');

    final isExpense = amount != null && amount > 0
        ? _detectIsExpense(normalized)
        : true;
    final paymentMethod = amount != null && amount > 0
        ? _detectPaymentMethod(normalized)
        : null;
    final description = amount != null && amount > 0
        ? _extractDescription(bestText, isExpense: isExpense)
        : _extractFileDescription(fileName, subject);
    final transactionDate = _extractDate(bestText) ?? capturedAt ?? DateTime.now();

    // Se não tem valor nem arquivo, não gera rascunho.
    if ((amount == null || amount <= 0) && !hasFile) return null;

    final rawTitle = subject ?? '';
    final rawText = text ?? '';

    return CapturedTransaction(
      id: _uuid.v4(),
      source: 'share',
      packageName: '',
      bankName: bankName,
      amount: amount ?? 0,
      description: description,
      isExpense: isExpense,
      paymentMethod: paymentMethod,
      capturedAt: capturedAt ?? DateTime.now(),
      transactionDate: transactionDate,
      rawTitle: rawTitle,
      rawText: rawText,
      fingerprint: _fingerprint('share', rawTitle, rawText, fileName ?? ''),
      status: 'pending',
    );
  }

  /// Retorna o nome amigável do banco a partir do package name.
  static String bankNameForPackage(String packageName) {
    return _bankNames[packageName] ?? 'Banco';
  }

  CapturedTransaction? _parseInternal({
    required String rawText,
    required String source,
    required String packageName,
    required String bankName,
    required DateTime capturedAt,
    required DateTime transactionDate,
    required String rawTitle,
    required String rawTextField,
    required String fingerprintSeed,
  }) {
    final normalized = _normalize(rawText);

    if (_isPromotional(normalized)) return null;

    final amount = _extractAmount(rawText);
    if (amount == null || amount <= 0) return null;

    final isExpense = _detectIsExpense(normalized);
    final paymentMethod = _detectPaymentMethod(normalized);
    final description = _extractDescription(rawText, isExpense: isExpense);

    return CapturedTransaction(
      id: _uuid.v4(),
      source: source,
      packageName: packageName,
      bankName: bankName,
      amount: amount,
      description: description,
      isExpense: isExpense,
      paymentMethod: paymentMethod,
      capturedAt: capturedAt,
      transactionDate: transactionDate,
      rawTitle: rawTitle,
      rawText: rawTextField,
      fingerprint: _fingerprint(source, rawTitle, rawTextField, ''),
      status: 'pending',
    );
  }

  String _join(String? subject, String? text) {
    final parts = <String>[
      if (subject != null && subject.trim().isNotEmpty) subject.trim(),
      if (text != null && text.trim().isNotEmpty) text.trim(),
    ];
    return parts.join(' ');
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
        .replaceAll(r'R$', 'R\$')
        .trim();
  }

  bool _isPromotional(String normalized) {
    for (final marker in _promotionalMarkers) {
      if (normalized.contains(marker)) return true;
    }
    return false;
  }

  double? _extractAmount(String text) {
    final match = _currencyRegex.firstMatch(text);
    if (match == null) return null;
    return _parseNumber(match.group(1)!);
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

  DateTime? _extractDate(String text) {
    final match = _dateRegex.firstMatch(text);
    if (match == null) return null;
    final day = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final year = int.tryParse(match.group(3)!);
    if (day == null || month == null || year == null) return null;
    return DateTime(year, month, day);
  }

  bool _detectIsExpense(String normalized) {
    // Se houver marcadores claros de receita, não é despesa.
    for (final marker in _incomeMarkers) {
      if (normalized.contains(marker)) return false;
    }
    // Se houver marcadores claros de despesa, é despesa.
    for (final marker in _expenseMarkers) {
      if (normalized.contains(marker)) return true;
    }
    // Fallback: a maioria das notificações bancárias com valor são despesas.
    return true;
  }

  String? _detectPaymentMethod(String normalized) {
    final keys = _paymentMethodKeywords.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final key in keys) {
      if (normalized.contains(key)) {
        return _paymentMethodKeywords[key];
      }
    }
    // "Cartão" genérico sem especificação de débito é interpretado como crédito.
    if (normalized.contains('cartao') || normalized.contains('cartão')) {
      return PaymentMethods.creditCard;
    }
    return null;
  }

  String _detectBankName(String text) {
    final normalized = _normalize(text);
    final keys = _bankNameByKeyword.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final key in keys) {
      if (normalized.contains(key)) {
        return _bankNameByKeyword[key]!;
      }
    }
    return 'Comprovante';
  }

  String _extractDescription(String text, {required bool isExpense}) {
    final normalized = _normalize(text);

    // 1. Em comprovantes multi-linha, prioriza rótulos explícitos.
    final labeledMatch = RegExp(
      r'(?:destinat[aá]rio|benefici[aá]rio|estabelecimento|recebedor|favorecido|remetente|pagador)\s*:\s*([^\n\r]+)',
      caseSensitive: false,
    ).firstMatch(text);
    if (labeledMatch != null) {
      final value = labeledMatch.group(1)!.trim();
      if (value.isNotEmpty) {
        return (!isExpense && normalized.contains('pix'))
            ? 'Pix - $value'
            : value;
      }
    }

    // 2. Trabalha com o texto original para preservar acentos no resultado.
    var cleaned = text
        .replaceAll(_currencyRegex, ' ')
        .replaceAll(_dateRegex, ' ');

    // Tokeniza por espaços para evitar que regex \b corte palavras com acentos.
    final stopWords = {
      'de', 'do', 'da', 'dos', 'das', 'no', 'na', 'nos', 'nas', 'em',
      'para', 'pra', 'pelo', 'pela', 'com', 'por', 'a', 'o', 'as', 'os',
      'um', 'uma', 'uns', 'umas', 'seu', 'sua', 'seus', 'suas',
      'voce', 'você', 'valor', 'data', 'comprovante', 'transferencia',
      'transferência', 'pagamento', 'fez', 'aprovada', 'aprovado',
    };
    final bankWords = _bankNameByKeyword.keys.toSet();
    final pmKeys = _paymentMethodKeywords.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final allMarkers = <String>[
      ..._incomeMarkers,
      ..._expenseMarkers,
    ];

    // Substitui marcadores compostos e frases antes da tokenização.
    cleaned = cleaned
        .replaceAll(RegExp(r'final\s+\d+', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'no\s+cartao', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'no\s+cartão', caseSensitive: false), ' ');

    for (final marker in allMarkers) {
      cleaned = cleaned.replaceAll(
        RegExp(RegExp.escape(marker), caseSensitive: false),
        ' ',
      );
    }

    // Processa palavra por palavra para evitar cortes indesejados.
    var words = cleaned
        .replaceAll(
          RegExp(r"[^a-zA-Z0-9áàãâéêíóôõúçñÁÀÃÂÉÊÍÓÔÕÚÇÑ\s]"),
          ' ',
        )
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && w.length > 1)
        .toList();

    words = words.where((w) {
      final lower = w.toLowerCase();
      final norm = _normalize(w);
      if (stopWords.contains(lower) || stopWords.contains(norm)) return false;
      if (bankWords.contains(norm)) return false;
      if (lower == 'cartao' || lower == 'cartão') return false;
      for (final key in pmKeys) {
        if (lower == key || norm == key) return false;
      }
      return true;
    }).toList();

    if (words.isEmpty) {
      return isExpense ? 'Compra bancária' : 'Recebimento';
    }

    var description = words
        .map((w) => w.substring(0, 1).toUpperCase() + w.substring(1).toLowerCase())
        .join(' ');

    if (!isExpense && normalized.contains('pix')) {
      description = 'Pix - $description';
    }

    return description;
  }

  String _extractFileDescription(String? fileName, String? subject) {
    final raw = fileName?.trim().isNotEmpty == true
        ? fileName!
        : (subject?.trim().isNotEmpty == true ? subject! : 'Comprovante compartilhado');
    // Remove extensão comum.
    return raw.replaceAll(RegExp(r'\.(pdf|png|jpg|jpeg)$', caseSensitive: false), '');
  }

  String _fingerprint(String source, String title, String text, String fileName) {
    return '$source|$title|$text|$fileName';
  }
}
