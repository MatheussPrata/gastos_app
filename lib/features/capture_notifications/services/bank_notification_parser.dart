import 'package:gastos_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart';
import 'package:uuid/uuid.dart';

/// Parser puro de notificações bancárias brasileiras.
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
  };

  static final RegExp _currencyRegex = RegExp(
    r'R\$\s*([\d.]+(?:,\d+)?|[\d,]+(?:\.\d+)?|\d+)',
    caseSensitive: false,
  );

  /// Faz o parse de uma notificação bruta.
  /// Retorna null se for promocional ou não contiver valor monetário.
  CapturedTransaction? parse(ParsedBankNotification notification) {
    final rawText = '${notification.title} ${notification.text}';
    final normalized = _normalize(rawText);

    if (_isPromotional(normalized)) return null;

    final amount = _extractAmount(rawText);
    if (amount == null || amount <= 0) return null;

    final isExpense = _detectIsExpense(normalized);
    final paymentMethod = _detectPaymentMethod(normalized);
    final description = _extractDescription(rawText, isExpense: isExpense);
    final bankName = _bankNames[notification.packageName] ?? 'Banco';
    final fingerprint = _fingerprint(
      notification.packageName,
      notification.title,
      notification.text,
    );

    return CapturedTransaction(
      id: _uuid.v4(),
      source: 'notification',
      packageName: notification.packageName,
      bankName: bankName,
      amount: amount,
      description: description,
      isExpense: isExpense,
      paymentMethod: paymentMethod,
      capturedAt: notification.capturedAt,
      transactionDate: notification.capturedAt,
      rawTitle: notification.title,
      rawText: notification.text,
      fingerprint: fingerprint,
      status: 'pending',
    );
  }

  /// Retorna o nome amigável do banco a partir do package name.
  static String bankNameForPackage(String packageName) {
    return _bankNames[packageName] ?? 'Banco';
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

  String _extractDescription(String text, {required bool isExpense}) {
    // Trabalha com o texto original para preservar acentos no resultado.
    var cleaned = text.replaceAll(_currencyRegex, ' ');
    final normalized = _normalize(text);

    // Tokeniza por espaços para evitar que regex \b corte palavras com acentos.
    final stopWords = {
      'de', 'do', 'da', 'dos', 'das', 'no', 'na', 'nos', 'nas', 'em',
      'para', 'pra', 'pelo', 'pela', 'com', 'por', 'a', 'o', 'as', 'os',
      'um', 'uma', 'uns', 'umas', 'seu', 'sua', 'seus', 'suas',
      'voce', 'você',
    };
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
      if (stopWords.contains(lower)) return false;
      if (lower == 'cartao' || lower == 'cartão') return false;
      for (final key in pmKeys) {
        if (lower == key || lower.contains(key)) {
          // Só remove se a palavra for exatamente o marcador ou parte clara.
          if (lower == key) return false;
        }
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

  String _fingerprint(String packageName, String title, String text) {
    return '$packageName|$title|$text';
  }
}
