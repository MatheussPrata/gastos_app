import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_app/features/imports/services/ofx_parser_service.dart';

void main() {
  group('OfxParserService', () {
    test('parse OFX SGML com tags sem fechamento', () {
      final ofx = '''OFXHEADER:100
DATA:OFXSGML
VERSION:102
SECURITY:NONE
ENCODING:UTF-8
<OFX>
<BANKMSGSRSV1>
<STMTTRNRS>
<STMTRS>
<BANKTRANLIST>
<STMTTRN>
<TRNTYPE>DEBIT
<DTPOSTED>20261115
<TRNAMT>-50.00
<FITID>123456
<NAME>Supermercado Central
</STMTTRN>
<STMTTRN>
<TRNTYPE>CREDIT
<DTPOSTED>20261114
<TRNAMT>2500.00
<FITID>654321
<NAME>Salário
</STMTTRN>
</BANKTRANLIST>
</STMTRS>
</STMTTRNRS>
</BANKMSGSRSV1>
</OFX>'''
          .replaceAll('\n', '\r\n');

      final result = OfxParserService.parse(
        Uint8List.fromList(utf8.encode(ofx)),
        'extrato.ofx',
      );

      expect(result.fileType, 'ofx');
      expect(result.transactions.length, 2);

      final expense = result.transactions.first;
      expect(expense.rawDescription, 'Supermercado Central');
      expect(expense.amount, 50.0);
      expect(expense.isExpense, isTrue);
      expect(expense.date, DateTime(2026, 11, 15));
      expect(expense.fitId, '123456');

      final income = result.transactions.last;
      expect(income.rawDescription, 'Salário');
      expect(income.amount, 2500.0);
      expect(income.isExpense, isFalse);
      expect(income.date, DateTime(2026, 11, 14));
    });

    test('detecta parcelamento no MEMO', () {
      final ofx = '''<OFX>
<BANKTRANLIST>
<STMTTRN>
<TRNTYPE>DEBIT
<DTPOSTED>20261110
<TRNAMT>-1200.00
<FITID>p1
<NAME>LOJA X
<MEMO>LOJA X 04/12</MEMO>
</STMTTRN>
</BANKTRANLIST>
</OFX>'''
          .replaceAll('\n', '\r\n');

      final result = OfxParserService.parse(
        Uint8List.fromList(utf8.encode(ofx)),
        'nubank.ofx',
      );

      expect(result.transactions.length, 1);
      final tx = result.transactions.first;
      expect(tx.description, 'LOJA X');
      expect(tx.currentInstallment, 4);
      expect(tx.totalInstallments, 12);
      expect(tx.expandInstallments, isTrue);
    });

    test('decodifica Latin1 corretamente', () {
      final ofx = '''<OFX>
<BANKTRANLIST>
<STMTTRN>
<TRNTYPE>DEBIT
<DTPOSTED>20261120
<TRNAMT>-89.90
<FITID>l1
<NAME>Padaria SÃO JOÃO</NAME>
</STMTTRN>
</BANKTRANLIST>
</OFX>'''
          .replaceAll('\n', '\r\n');

      final latin1Bytes = latin1.encode(ofx);
      final result = OfxParserService.parse(
        Uint8List.fromList(latin1Bytes),
        'itau.ofx',
      );

      expect(result.transactions.first.rawDescription, 'Padaria SÃO JOÃO');
    });

    test('rejeita arquivo maior que 10 MB', () {
      final huge = Uint8List(11 * 1024 * 1024);
      final result = OfxParserService.parse(huge, 'huge.ofx');
      expect(result.transactions, isEmpty);
      expect(result.warnings.first, contains('10 MB'));
    });

    test('detecta banco pelo BANKID', () {
      final ofx = '''<OFX>
<FI>
<ORG>Unknown</ORG>
<FID>000</FID>
</FI>
<BANKMSGSRSV1>
<STMTRS>
<BANKACCTFROM>
<BANKID>260</BANKID>
</BANKACCTFROM>
<BANKTRANLIST>
<STMTTRN>
<TRNTYPE>DEBIT
<DTPOSTED>20261101
<TRNAMT>-10.00
<FITID>x1
<NAME>Teste</NAME>
</STMTTRN>
</BANKTRANLIST>
</STMTRS>
</BANKMSGSRSV1>
</OFX>'''
          .replaceAll('\n', '\r\n');

      final result = OfxParserService.parse(
        Uint8List.fromList(utf8.encode(ofx)),
        'nubank.ofx',
      );
      expect(result.detectedBank, 'Nubank');
    });
  });
}
