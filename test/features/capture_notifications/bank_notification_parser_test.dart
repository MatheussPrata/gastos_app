import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:kuanto_app/features/capture_notifications/services/bank_notification_parser.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';

void main() {
  const parser = BankNotificationParser();
  final baseDate = DateTime(2026, 11, 29);

  ParsedBankNotification _notify({
    required String packageName,
    required String title,
    required String text,
  }) {
    return ParsedBankNotification(
      packageName: packageName,
      title: title,
      text: text,
      capturedAt: baseDate,
    );
  }

  group('BankNotificationParser', () {
    test('Nubank: compra no crédito', () {
      final n = _notify(
        packageName: 'com.nu.production',
        title: 'Compra aprovada',
        text: 'Compra aprovada de R\$ 45,90 em PADARIA CENTRAL no cartão final 1234',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'Nubank');
      expect(result.amount, 45.9);
      expect(result.description, 'Padaria Central');
      expect(result.isExpense, isTrue);
      expect(result.paymentMethod, PaymentMethods.creditCard);
    });

    test('Inter: Pix recebido', () {
      final n = _notify(
        packageName: 'br.com.intermedium',
        title: 'Pix recebido',
        text: 'Você recebeu um Pix de R\$ 150,00 de João Silva',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'Inter');
      expect(result.amount, 150.0);
      expect(result.description, 'Pix - João Silva');
      expect(result.isExpense, isFalse);
      expect(result.paymentMethod, PaymentMethods.pix);
    });

    test('Itaú: compra no débito', () {
      final n = _notify(
        packageName: 'com.itau',
        title: 'Débito realizado',
        text: 'Débito de R\$ 89,50 em POSTO IPRANGA no cartão final 4321',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'Itaú');
      expect(result.amount, 89.5);
      expect(result.isExpense, isTrue);
      expect(result.paymentMethod, PaymentMethods.debitCard);
    });

    test('Bradesco: transferência enviada', () {
      final n = _notify(
        packageName: 'com.bradesco',
        title: 'Transferência enviada',
        text: 'Você transferiu R\$ 250,00 para Maria Oliveira',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'Bradesco');
      expect(result.amount, 250.0);
      expect(result.isExpense, isTrue);
      expect(result.paymentMethod, PaymentMethods.pix);
    });

    test('Santander: pagamento efetuado', () {
      final n = _notify(
        packageName: 'com.santander.app',
        title: 'Pagamento efetuado',
        text: 'Pagamento de R\$ 1.200,00 em NETFLIX.COM efetuado com sucesso',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'Santander');
      expect(result.amount, 1200.0);
      expect(result.isExpense, isTrue);
    });

    test('Banco do Brasil: Pix enviado', () {
      final n = _notify(
        packageName: 'br.com.bb.android',
        title: 'Pix enviado',
        text: 'Pix enviado no valor de R\$ 37,00 para Pedro Souza',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'Banco do Brasil');
      expect(result.amount, 37.0);
      expect(result.isExpense, isTrue);
      expect(result.paymentMethod, PaymentMethods.pix);
    });

    test('Caixa: compra aprovada', () {
      final n = _notify(
        packageName: 'br.com.gabba.Caixa',
        title: 'Compra aprovada',
        text: 'Compra no valor de R\$ 512,34 em SUPERMERCADO EXTRA aprovada',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'Caixa');
      expect(result.amount, 512.34);
      expect(result.isExpense, isTrue);
    });

    test('C6 Bank: compra no crédito', () {
      final n = _notify(
        packageName: 'com.c6bank.app',
        title: 'Você gastou',
        text: 'Você gastou R\$ 78,90 no C6 CARREFOUR no crédito',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'C6 Bank');
      expect(result.amount, 78.9);
      expect(result.paymentMethod, PaymentMethods.creditCard);
    });

    test('Mercado Pago: pagamento QR', () {
      final n = _notify(
        packageName: 'com.mercadopago.wallet',
        title: 'Pagamento aprovado',
        text: 'Pagamento de R\$ 23,50 em Padaria Doce Vida aprovado',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'Mercado Pago');
      expect(result.amount, 23.5);
      expect(result.isExpense, isTrue);
    });

    test('PicPay: envio para amigo', () {
      final n = _notify(
        packageName: 'com.picpay',
        title: 'Pagamento enviado',
        text: 'Você pagou R\$ 55,00 para @anaflix',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'PicPay');
      expect(result.amount, 55.0);
      expect(result.isExpense, isTrue);
    });

    test('XP: estorno de valor', () {
      final n = _notify(
        packageName: 'br.com.xp.carteira',
        title: 'Estorno',
        text: 'Estorno no valor de R\$ 199,99 identificado em sua conta',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'XP');
      expect(result.amount, 199.99);
      expect(result.isExpense, isFalse);
    });

    test('PagBank: depósito recebido', () {
      final n = _notify(
        packageName: 'br.com.uol.ps.myaccount',
        title: 'Depósito recebido',
        text: 'Você recebeu um depósito de R\$ 3.000,00 de Empresa X',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'PagBank');
      expect(result.amount, 3000.0);
      expect(result.isExpense, isFalse);
    });

    test('BTG: transferência recebida', () {
      final n = _notify(
        packageName: 'com.btg.pactual.digital.mobile',
        title: 'Transferência recebida',
        text: 'Transferência recebida de R\$ 450,00 de Carlos Eduardo',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.bankName, 'BTG');
      expect(result.amount, 450.0);
      expect(result.isExpense, isFalse);
      expect(result.paymentMethod, PaymentMethods.pix);
    });

    test('ignora notificação promocional de fatura fechou', () {
      final n = _notify(
        packageName: 'com.nu.production',
        title: 'Sua fatura fechou',
        text: 'Sua fatura de R\$ 1.500,00 fechou. Parcele sua fatura!',
      );
      final result = parser.parse(n);
      expect(result, isNull);
    });

    test('ignora código de verificação/token', () {
      final n = _notify(
        packageName: 'com.itau',
        title: 'Código de verificação',
        text: 'Seu código de verificação é 123456. Não compartilhe.',
      );
      final result = parser.parse(n);
      expect(result, isNull);
    });

    test('ignora notificação sem valor monetário', () {
      final n = _notify(
        packageName: 'com.nu.production',
        title: 'Bem-vindo',
        text: 'Aproveite as vantagens do seu cartão Nubank',
      );
      final result = parser.parse(n);
      expect(result, isNull);
    });

    test('detecta cartão de débito explicitamente', () {
      final n = _notify(
        packageName: 'com.bradesco.cartoes',
        title: 'Compra no débito',
        text: 'Compra no débito de R\$ 12,30 em LANCHONETE SABOR aprovada',
      );
      final result = parser.parse(n);
      expect(result, isNotNull);
      expect(result!.paymentMethod, PaymentMethods.debitCard);
    });
  });

  group('parseSharedReceipt', () {
    test('Pix enviado - Nubank (multi-linha)', () {
      final result = parser.parseSharedReceipt(
        subject: 'Comprovante de transferência Pix - Nubank',
        text: 'Valor: R\$ 125,50\nDestinatário: Padaria Central\nData: 28/11/2026',
      );
      expect(result, isNotNull);
      expect(result!.bankName, 'Nubank');
      expect(result.amount, 125.5);
      expect(result.isExpense, isTrue);
      expect(result.paymentMethod, PaymentMethods.pix);
      expect(result.description, 'Padaria Central');
      expect(result.transactionDate, DateTime(2026, 11, 28));
    });

    test('Pix enviado - frase curta', () {
      final result = parser.parseSharedReceipt(
        text: 'Você fez um Pix de R\$ 80,00 para João Silva',
      );
      expect(result, isNotNull);
      expect(result!.amount, 80.0);
      expect(result.isExpense, isTrue);
      expect(result.paymentMethod, PaymentMethods.pix);
      expect(result.description, 'João Silva');
    });

    test('Pix recebido', () {
      final result = parser.parseSharedReceipt(
        text: 'Pix recebido no valor de R\$ 500,00 de Maria Souza',
      );
      expect(result, isNotNull);
      expect(result!.amount, 500.0);
      expect(result.isExpense, isFalse);
      expect(result.paymentMethod, PaymentMethods.pix);
      expect(result.description, 'Pix - Maria Souza');
    });

    test('Pagamento de boleto', () {
      final result = parser.parseSharedReceipt(
        text: 'Pagamento de boleto R\$ 210,00 - Copel Energia',
      );
      expect(result, isNotNull);
      expect(result!.amount, 210.0);
      expect(result.isExpense, isTrue);
      expect(result.paymentMethod, PaymentMethods.boleto);
      expect(result.description, 'Copel Energia');
    });

    test('Compra no cartão Nubank', () {
      final result = parser.parseSharedReceipt(
        subject: 'Compra aprovada no cartão Nubank',
        text: 'Compra aprovada no cartão Nubank R\$ 45,90 em Supermercado Muffato',
      );
      expect(result, isNotNull);
      expect(result!.bankName, 'Nubank');
      expect(result.amount, 45.9);
      expect(result.isExpense, isTrue);
      expect(result.paymentMethod, PaymentMethods.creditCard);
      expect(result.description, 'Supermercado Muffato');
    });

    test('texto genérico com valor retorna rascunho', () {
      final result = parser.parseSharedReceipt(
        text: 'Transferência de R\$ 33,00 para Conta Corrente',
      );
      expect(result, isNotNull);
      expect(result!.amount, 33.0);
      expect(result.isExpense, isTrue);
      expect(result.description, 'Conta Corrente');
    });

    test('apenas imagem/PDF sem valor retorna rascunho amount 0', () {
      final result = parser.parseSharedReceipt(
        subject: 'comprovante.pdf',
        fileName: 'comprovante.pdf',
        mimeType: 'application/pdf',
      );
      expect(result, isNotNull);
      expect(result!.amount, 0.0);
      expect(result.isExpense, isTrue);
      expect(result.description, 'comprovante');
    });

    test('ignora promocional compartilhado', () {
      final result = parser.parseSharedReceipt(
        text: 'Sua fatura de R\$ 1.500,00 fechou. Parcele sua fatura!',
      );
      expect(result, isNull);
    });
  });
}
