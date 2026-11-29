import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_app/features/imports/services/pdf_statement_parser_service.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() {
  const mercadoPagoInvoiceText = '''
Matheus Esteque Prata
Emitida em: 19/11/2026
Olá, Matheus
Essa é sua fatura de novembro
Total a pagar
R\$ 1.564,56
Vence em
23/11/2026
Limite total
R\$ 6.100,00
Saque total
R\$ 50,00
Parcelamento de fatura
Até 1 + 15x R\$ 177,07
Pagamento mínimo
R\$ 234,69
Resumo da fatura
Consumos de 19/10 a 18/11 R\$ 1.564,56
Tarifas e encargos R\$ 0,00
Multas por atraso R\$ 0,00
Total da fatura de outubro R\$ 1.856,40
Juros do mês anterior R\$ 0,00
Pagamentos e créditos devolvidos R\$ 1.856,40
Total R\$ 1.564,56
Pague sua fatura pelo app Mercado Pago

Matheus Esteque Prata
Vencimento: 23/11/2026
Detalhes de consumo
Movimentações na fatura
Data Movimentações Valor em R\$
20/10 Pagamento da fatura de outubro/2026 R\$ 1.856,40
Cartão Visa [************7478]
Data Movimentações Valor em R\$
22/09 MERCADOLIVRE*MERCADOLIVRE Parcela 2 de 2 R\$ 72,50
22/09 MERCADOLIVRE*MERCADOLIVRE Parcela 2 de 2 R\$ 32,72
20/10 BMB*COPEL R\$ 239,80
25/10 MP*MELIMAIS R\$ 9,90
26/10 MP*IMPAKTCOM R\$ 45,84
08/11 TikTok Shop *Tik Parcela 1 de 6 R\$ 100,40
17/11 AMAZON BR *Amazon BR R\$ 59,09
17/11 MERCADOLIVRE*MERCADOLI R\$ 315,19
Total R\$ 875,44
Cartão Visa [************0909]
Data Movimentações Valor em R\$
10/10 DIAS MOTO PECAS Parcela 2 de 2 R\$ 74,50

Matheus Esteque Prata
Vencimento: 23/11/2026
Cartão Visa [************0909]
Data Movimentações Valor em R\$
21/10 MERCADO PARQUE R\$ 12,70
24/10 TRIUNFO SUPERMERCADOS R\$ 37,44
25/10 POSTO BANDEIRANTES R\$ 30,00
25/10 PAYGO*CHIQUINHO SORVET R\$ 17,50
27/10 METALMAX PARANAVAI COM R\$ 38,00
28/10 PaisFilhos R\$ 3,32
30/10 VANDERMAQ R\$ 44,00
30/10 GUGUY SUPERMERCADO R\$ 11,38
31/10 RAMIN E SOUZA LTDA R\$ 8,29
31/10 MERCADO PARQUE R\$ 15,00
01/11 PAYGO*CHIQUINHO SORVET R\$ 34,00
05/11 REDE DE POSTOS CIAFLE R\$ 2,00
05/11 BEM LTDA R\$ 4,99
16/11 MERCADO PARQUE R\$ 6,00
20/07 PARAISO DAS CAMAS Parcela 4 de 12 R\$ 350,00
Total R\$ 689,12
''';

  group('PdfStatementParserService', () {
    test('extrai todos os consumos da fatura Mercado Pago ignorando totais e pagamento', () {
      final result = PdfStatementParserService.parseText(
        mercadoPagoInvoiceText,
        'fatura_mercado_pago_nov_2026.pdf',
      );

      expect(result.fileType, 'pdf');
      expect(result.detectedBank, 'Mercado Pago');
      expect(result.transactions.length, 24);

      // Soma exata dos consumos da fatura: R$ 875,44 + R$ 689,12 = R$ 1.564,56
      final total = result.transactions.fold<double>(
        0,
        (sum, tx) => sum + tx.amount,
      );
      expect(total, closeTo(1564.56, 0.01));

      // Não deve incluir pagamento da fatura anterior nem linhas de total
      expect(
        result.transactions.any(
          (t) => t.rawDescription.toLowerCase().contains('pagamento da fatura'),
        ),
        isFalse,
      );

      // Todas devem vir como despesa de cartão de crédito
      for (final tx in result.transactions) {
        expect(tx.isExpense, isTrue);
        expect(tx.paymentMethod, PaymentMethods.creditCard);
      }

      // Verifica PARAISO DAS CAMAS Parcela 4 de 12 (compra original 20/07/2026)
      final cama = result.transactions.firstWhere(
        (t) => t.description.toUpperCase().contains('PARAISO DAS CAMAS'),
      );
      expect(cama.amount, 350.0);
      expect(cama.currentInstallment, 4);
      expect(cama.totalInstallments, 12);
      expect(cama.expandInstallments, isTrue);
      // Data ajustada para a parcela 4 (20/10/2026) para que a parcela 1 fique em 20/07/2026
      expect(cama.date, DateTime(2026, 10, 20));
    });

    test('suporta linhas quebradas pelo extrator de PDF', () {
      const multilineText = '''
Mercado Pago
Vencimento: 23/11/2026
Cartão Visa [************0909]
20/07
PARAISO DAS CAMAS
Parcela 4 de 12
R\$ 350,00
21/10
MERCADO PARQUE
R\$ 12,70
Total
R\$ 362,70
''';

      final result = PdfStatementParserService.parseText(
        multilineText,
        'fatura_quebrada.pdf',
      );

      expect(result.transactions.length, 2);
      expect(result.transactions[0].description, 'PARAISO DAS CAMAS');
      expect(result.transactions[0].currentInstallment, 4);
      expect(result.transactions[0].totalInstallments, 12);
      expect(result.transactions[0].amount, 350.0);
      expect(result.transactions[1].description, 'MERCADO PARQUE');
      expect(result.transactions[1].amount, 12.7);
    });

    test('extrai texto e parseia PDF real gerado via Syncfusion', () async {
      final doc = PdfDocument();
      final page = doc.pages.add();
      page.graphics.drawString(
        'Mercado Pago\nVencimento: 23/11/2026\nCartao Visa\n'
        '20/10 BMB*COPEL R\$ 239,80\n'
        '20/07 PARAISO DAS CAMAS Parcela 4 de 12 R\$ 350,00',
        PdfStandardFont(PdfFontFamily.helvetica, 12),
      );
      final bytes = Uint8List.fromList(await doc.save());
      doc.dispose();

      final result = PdfStatementParserService.parse(bytes, 'fatura_real.pdf');
      expect(result.detectedBank, 'Mercado Pago');
      expect(result.transactions.length, 2);
      expect(result.transactions[0].amount, 239.8);
      expect(result.transactions[1].currentInstallment, 4);
      expect(result.transactions[1].totalInstallments, 12);
    });

    test('parse extrato de CONTA Mercado Pago com saldo por transação', () {
      const text = '''
EXTRATO DE CONTA
Período: 01-12-2025 a 31-12-2025
Saldo inicial: R\$ 1.500,00
Entradas: R\$ 3.450,00
Saídas: R\$ -2.100,50
Saldo final: R\$ 2.849,50
DETALHE DOS MOVIMENTOS
Data Descrição ID da operação Valor Saldo
02-12-2025 Transferência Pix recebida - Maria 12345678901 + 1.200,00 2.700,00
05-12-2025 Pagamento de contas - Energia 12345678902 - 250,50 2.449,50
10-12-2025 Compra no cartão de débito - Supermercado 12345678903 R\$ -350,00 R\$ 2.099,50
15-12-2025 Pagamento de fatura Cartão Mercado Pago 12345678904 -R\$ 500,00 R\$ 1.599,50
Mercado Pago Instituição de Pagamento Ltda.
''';

      final result = PdfStatementParserService.parseText(
        text,
        'extrato_conta_mercado_pago_dez_2025.pdf',
      );

      expect(result.detectedBank, 'Mercado Pago');
      expect(result.transactions.length, 4);

      final amounts = result.transactions.map((t) => t.amount).toList();
      expect(amounts, [1200.0, 250.5, 350.0, 500.0]);

      final expenses = result.transactions.map((t) => t.isExpense).toList();
      expect(expenses, [false, true, true, true]);

      final dates = result.transactions.map((t) => t.date).toList();
      expect(dates, [
        DateTime(2025, 12, 2),
        DateTime(2025, 12, 5),
        DateTime(2025, 12, 10),
        DateTime(2025, 12, 15),
      ]);

      for (final tx in result.transactions) {
        expect(tx.paymentMethod, '');
      }

      expect(
        result.transactions[0].description,
        'Transferência Pix recebida Maria',
      );
      expect(
        result.transactions[1].description,
        'Pagamento de contas Energia',
      );
      expect(
        result.transactions[2].description,
        'Compra no cartão de débito Supermercado',
      );
      expect(
        result.transactions[3].description,
        'Pagamento de fatura Cartão Mercado Pago',
      );
    });

    test('parse extrato de CONTA Nubank com blocos de data', () {
      const text = '''
Nu Pagamentos S.A.
10 JANEIRO DE 2026
Total de entradas + 3.500,00
Salário / Transferência recebida 3.500,00
Saldo do dia 2.212,50
15 JANEIRO DE 2026
Total de saídas - 1.200,00
Transferência enviada pelo Pix 500,00
CPF 123.456.789-00 Agência 0001 Conta 12345-6
Pagamento de boleto - Conta de Luz 700,00
Saldo do dia 2.212,50
Nu Pagamentos S.A.
''';

      final result = PdfStatementParserService.parseText(
        text,
        'extrato_conta_nubank_jan_2026.pdf',
      );

      expect(result.detectedBank, 'Nubank');
      expect(result.transactions.length, 3);

      expect(result.transactions[0].amount, 3500.0);
      expect(result.transactions[0].isExpense, false);
      expect(result.transactions[0].date, DateTime(2026, 1, 10));

      expect(result.transactions[1].amount, 500.0);
      expect(result.transactions[1].isExpense, true);
      expect(result.transactions[1].date, DateTime(2026, 1, 15));

      expect(result.transactions[2].amount, 700.0);
      expect(result.transactions[2].isExpense, true);
      expect(result.transactions[2].date, DateTime(2026, 1, 15));
    });

    test('parse fatura de CARTÃO Nubank ignorando pagamento recebido', () {
      const text = '''
NUBANK S.A.
Vencimento: 10 FEV 2026
TRANSAÇÕES DE 05 JAN A 03 FEV
01 JAN SUPERMERCADO EXTRA SP R\$ 250,00
10 FEV UBER *UBER TRIP R\$ 27,90
05 MAR PAGAMENTO RECEBIDO - R\$ 1.558,27
''';

      final result = PdfStatementParserService.parseText(
        text,
        'fatura_cartao_nubank_fev_2026.pdf',
      );

      expect(result.detectedBank, 'Nubank');
      expect(result.transactions.length, 2);

      for (final tx in result.transactions) {
        expect(tx.isExpense, isTrue);
        expect(tx.paymentMethod, PaymentMethods.creditCard);
      }

      expect(result.transactions[0].amount, 250.0);
      expect(result.transactions[0].description, 'SUPERMERCADO EXTRA SP');
      expect(result.transactions[0].date, DateTime(2026, 1, 1));

      expect(result.transactions[1].amount, 27.9);
      expect(result.transactions[1].description, 'UBER *UBER TRIP');
      expect(result.transactions[1].date, DateTime(2026, 2, 10));
    });

    test('parse extrato de CONTA Banco Inter com saldo por transação', () {
      const text = '''
Instituição: Banco Inter
2 de Janeiro de 2025
Saldo do dia: R\$ 7.000,64
Valor Saldo por transação
Pix enviado: "Cp :18236120-Fulano" -R\$ 5.000,00 R\$ 7.000,64
10 de Janeiro de 2025
Saldo do dia: R\$ 6.650,64
Pix recebido: "Empresa" R\$ 1.000,00 R\$ 6.800,64
Pagamento -R\$ 150,00 R\$ 6.650,64
''';

      final result = PdfStatementParserService.parseText(
        text,
        'extrato_conta_inter_jan_2025.pdf',
      );

      expect(result.detectedBank, 'Inter');
      expect(result.transactions.length, 3);

      expect(result.transactions[0].amount, 5000.0);
      expect(result.transactions[0].isExpense, true);
      expect(result.transactions[0].date, DateTime(2025, 1, 2));

      expect(result.transactions[1].amount, 1000.0);
      expect(result.transactions[1].isExpense, false);
      expect(result.transactions[1].date, DateTime(2025, 1, 10));

      expect(result.transactions[2].amount, 150.0);
      expect(result.transactions[2].isExpense, true);
      expect(result.transactions[2].date, DateTime(2025, 1, 10));
    });

    test('parse extrato de CONTA e fatura de CARTÃO Itaú', () {
      const accountText = '''
BANCO ITAÚ S.A.
SALDO ANTERIOR 1.500,20 C
02/10 PIX - RECEBIDO - MARIA 350,00 C 1.850,20 C
03/10 PAGAMENTO DE CONCESSIONARIA 120,40 D 1.729,80 C
''';

      final accountResult = PdfStatementParserService.parseText(
        accountText,
        'extrato_conta_itau_out_2026.pdf',
      );

      expect(accountResult.detectedBank, 'Itaú');
      expect(accountResult.transactions.length, 2);

      expect(accountResult.transactions[0].amount, 350.0);
      expect(accountResult.transactions[0].isExpense, false);
      expect(accountResult.transactions[0].date, DateTime(2026, 10, 2));

      expect(accountResult.transactions[1].amount, 120.4);
      expect(accountResult.transactions[1].isExpense, true);
      expect(accountResult.transactions[1].date, DateTime(2026, 10, 3));

      const invoiceText = '''
ITAÚ UNIBANCO S.A.
FATURA DE CARTÃO DE CRÉDITO
VENCIMENTO: 15/11/2026
LANÇAMENTOS NACIONAIS
12/10 SUPERMERCADO EXTRA SA 250,40
''';

      final invoiceResult = PdfStatementParserService.parseText(
        invoiceText,
        'fatura_cartao_itau_nov_2026.pdf',
      );

      expect(invoiceResult.detectedBank, 'Itaú');
      expect(invoiceResult.transactions.length, 1);
      expect(invoiceResult.transactions.first.amount, 250.4);
      expect(invoiceResult.transactions.first.isExpense, true);
      expect(invoiceResult.transactions.first.paymentMethod, PaymentMethods.creditCard);
      expect(invoiceResult.transactions.first.date, DateTime(2026, 10, 12));
    });

    test('parse extrato de CONTA Bradesco inferindo débito/crédito pelo saldo', () {
      const text = '''
Bradesco
Extrato de Conta Corrente
01/10/2026 SALDO ANTERIOR 2.300,00
02/10/2026 DEPOSITO DINHEIRO 10 2.300,00 4.600,00
03/10/2026 PAGAMENTO LUZ 00231 150,00 4.450,00
''';

      final result = PdfStatementParserService.parseText(
        text,
        'extrato_conta_bradesco_out_2026.pdf',
      );

      expect(result.detectedBank, 'Bradesco');
      expect(result.transactions.length, 2);

      expect(result.transactions[0].amount, 2300.0);
      expect(result.transactions[0].isExpense, false);
      expect(result.transactions[0].date, DateTime(2026, 10, 2));

      expect(result.transactions[1].amount, 150.0);
      expect(result.transactions[1].isExpense, true);
      expect(result.transactions[1].date, DateTime(2026, 10, 3));
    });

    test('parse extrato de CONTA Santander', () {
      const text = '''
Santander
31/12/2025 SALDO ANTERIOR 11.593,11
02/01/2026 PAGAMENTO BOLETO 003211 -340,30 11.252,81
02/01/2026 PIX RECEBIDO MARIA 000000 1.200,00 12.452,81
''';

      final result = PdfStatementParserService.parseText(
        text,
        'extrato_conta_santander_jan_2026.pdf',
      );

      expect(result.detectedBank, 'Santander');
      expect(result.transactions.length, 2);

      expect(result.transactions[0].amount, 340.3);
      expect(result.transactions[0].isExpense, true);
      expect(result.transactions[0].date, DateTime(2026, 1, 2));

      expect(result.transactions[1].amount, 1200.0);
      expect(result.transactions[1].isExpense, false);
      expect(result.transactions[1].date, DateTime(2026, 1, 2));
    });

    test('parse extrato de CONTA Banco do Brasil importando pagto cartão como despesa', () {
      const text = '''
BANCO DO BRASIL S.A.
03/11/2026 Saldo Anterior 3.415,00 C
04/11/2026 Inss 874126 2.045,96 C
10/11/2026 Pagto cartao de credito 753229 875,75 D
Saldo 5.854,32 C
''';

      final result = PdfStatementParserService.parseText(
        text,
        'extrato_conta_bb_nov_2026.pdf',
      );

      expect(result.detectedBank, 'Banco do Brasil');
      expect(result.transactions.length, 2);

      expect(result.transactions[0].amount, 2045.96);
      expect(result.transactions[0].isExpense, false);
      expect(result.transactions[0].date, DateTime(2026, 11, 4));

      expect(result.transactions[1].amount, 875.75);
      expect(result.transactions[1].isExpense, true);
      expect(result.transactions[1].paymentMethod, '');
      expect(result.transactions[1].date, DateTime(2026, 11, 10));
    });

    test('parse extrato de CONTA Caixa Econômica Federal', () {
      const text = '''
CAIXA ECONOMICA FEDERAL
01/11/2026 SALDO ANTERIOR 1.250,30 C
05/11/2026 PIX RECEBIDO MARIA 000321 450,00 C
10/11/2026 COMPRA CARTAO SUPERMERCADO 887711 189,45 D
''';

      final result = PdfStatementParserService.parseText(
        text,
        'extrato_conta_caixa_nov_2026.pdf',
      );

      expect(result.detectedBank, 'Caixa');
      expect(result.transactions.length, 2);

      expect(result.transactions[0].amount, 450.0);
      expect(result.transactions[0].isExpense, false);
      expect(result.transactions[0].date, DateTime(2026, 11, 5));

      expect(result.transactions[1].amount, 189.45);
      expect(result.transactions[1].isExpense, true);
      expect(result.transactions[1].date, DateTime(2026, 11, 10));
    });

    test('parse extrato de CONTA C6 Bank', () {
      const text = '''
BANCO C6 S.A.
31/10/2026 SALDO DISPONÍVEL INICIAL 21.057,47
03/11/2026 TRANSF ENVIADA PIX 000000 50,00 D
03/11/2026 PIX RECEBIDO JULIANA 000000 1.500,00 C
''';

      final result = PdfStatementParserService.parseText(
        text,
        'extrato_conta_c6_nov_2026.pdf',
      );

      expect(result.detectedBank, 'C6 Bank');
      expect(result.transactions.length, 2);

      expect(result.transactions[0].amount, 50.0);
      expect(result.transactions[0].isExpense, true);
      expect(result.transactions[0].date, DateTime(2026, 11, 3));

      expect(result.transactions[1].amount, 1500.0);
      expect(result.transactions[1].isExpense, false);
      expect(result.transactions[1].date, DateTime(2026, 11, 3));
    });

    test(
      'classifica Pix recebido sem sinal como entrada e ignora caixinhas/reservas em PDF quebrado do Mercado Pago',
      () {
        const text = '''
EXTRATO DE CONTA
Período: 01-11-2026 a 30-11-2026
Saldo inicial:
R\$ 1.000,00
DETALHE DOS MOVIMENTOS
Data Descrição ID da operação Valor Saldo
02-11-2026
Transferência Pix recebida João Silva
12345678901
R\$ 250,00
R\$ 1.250,00
03-11-2026
Transferência Pix enviada Padaria Central
12345678902
\u2212R\$ 45,50
R\$ 1.204,50
04-11-2026
Dinheiro retirado de Caixinha Viagem
12345678903
R\$ 300,00
R\$ 1.504,50
05-11-2026
Dinheiro guardado no Cofrinho
12345678904
-R\$ 100,00
R\$ 1.404,50
06-11-2026
Retirado da reserva
12345678905
R\$ 50,00
R\$ 1.454,50
07-11-2026 Pix recebido Maria R\$ 120,00
Mercado Pago Instituição de Pagamento Ltda.
''';

        final result = PdfStatementParserService.parseText(
          text,
          'extrato_mp_quebrado.pdf',
        );

        expect(result.detectedBank, 'Mercado Pago');
        expect(result.transactions.length, 3);

        // Pix recebido sem '+' -> ENTRADA (isExpense == false)
        expect(result.transactions[0].amount, 250.0);
        expect(result.transactions[0].isExpense, false);
        expect(result.transactions[0].date, DateTime(2026, 11, 2));

        // Pix enviado com sinal Unicode minus -> SAÍDA (isExpense == true)
        expect(result.transactions[1].amount, 45.5);
        expect(result.transactions[1].isExpense, true);
        expect(result.transactions[1].date, DateTime(2026, 11, 3));

        // Pix recebido em linha única sem '+' e sem saldo -> ENTRADA
        expect(result.transactions[2].amount, 120.0);
        expect(result.transactions[2].isExpense, false);
        expect(result.transactions[2].date, DateTime(2026, 11, 7));
      },
    );
  });
}
