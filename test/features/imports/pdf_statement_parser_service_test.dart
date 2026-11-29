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
  });
}
