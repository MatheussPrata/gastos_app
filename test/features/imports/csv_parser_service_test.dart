import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_app/features/imports/services/csv_parser_service.dart';

void main() {
  group('CsvParserService', () {
    test('parse CSV do Nubank fatura com delimitador vírgula', () {
      final csv = '''Data,Descrição,Valor
15/11/2026,Supermercado Central,-50.00
14/11/2026,Salário,2500.00
10/11/2026,LOJA X 04/12,-1200.00'''
          .replaceAll('\n', '\r\n');

      final result = CsvParserService.parse(
        Uint8List.fromList(utf8.encode(csv)),
        'nubank_fatura.csv',
      );

      expect(result.fileType, 'csv');
      expect(result.transactions.length, 3);

      final expense = result.transactions[0];
      expect(expense.rawDescription, 'Supermercado Central');
      expect(expense.amount, 50.0);
      expect(expense.isExpense, isTrue);
      expect(expense.date, DateTime(2026, 11, 15));

      final income = result.transactions[1];
      expect(income.isExpense, isFalse);
      expect(income.amount, 2500.0);

      final installment = result.transactions[2];
      expect(installment.description, 'LOJA X');
      expect(installment.currentInstallment, 4);
      expect(installment.totalInstallments, 12);
    });

    test('parse CSV do Inter com delimitador ponto-e-vírgula e formato BRL', () {
      final csv = '''Data;Histórico;Valor
15/11/2026;Supermercado Central;-1.234,56
14/11/2026;Depósito recebido;2.500,00
10/11/2026;Cama 4/12;-1.200,00'''
          .replaceAll('\n', '\r\n');

      final result = CsvParserService.parse(
        Uint8List.fromList(utf8.encode(csv)),
        'inter.csv',
      );

      expect(result.transactions.length, 3);
      expect(result.transactions[0].amount, 1234.56);
      expect(result.transactions[0].isExpense, isTrue);
      expect(result.transactions[1].amount, 2500.0);
      expect(result.transactions[2].description, 'Cama');
      expect(result.transactions[2].currentInstallment, 4);
    });

    test('parse CSV do Itaú com coluna tipo separada', () {
      final csv = '''Data;Lançamento;Tipo;Valor
15/11/2026;Supermercado Central;DÉBITO;50,00
14/11/2026;Salário;CRÉDITO;2500,00'''
          .replaceAll('\n', '\r\n');

      final result = CsvParserService.parse(
        Uint8List.fromList(utf8.encode(csv)),
        'itau.csv',
      );

      expect(result.transactions.length, 2);
      expect(result.transactions[0].isExpense, isTrue);
      expect(result.transactions[0].amount, 50.0);
      expect(result.transactions[1].isExpense, isFalse);
      expect(result.transactions[1].amount, 2500.0);
    });

    test('parse CSV genérico com datas ISO e valores USD', () {
      final csv = '''date,description,amount
2026-11-15,Supermercado Central,-50.00
2026-11-14,Salário,2500.00'''
          .replaceAll('\n', '\r\n');

      final result = CsvParserService.parse(
        Uint8List.fromList(utf8.encode(csv)),
        'generic.csv',
      );

      expect(result.transactions.length, 2);
      expect(result.transactions[0].date, DateTime(2026, 11, 15));
      expect(result.transactions[0].amount, 50.0);
      expect(result.transactions[1].amount, 2500.0);
    });

    test('decodifica Latin1', () {
      final csv = 'Data;Histórico;Valor\n20/11/2026;Padaria SÃO JOÃO;-89,90'
          .replaceAll('\n', '\r\n');

      final result = CsvParserService.parse(
        Uint8List.fromList(latin1.encode(csv)),
        'latin.csv',
      );

      expect(result.transactions.first.rawDescription, 'Padaria SÃO JOÃO');
    });

    test('rejeita arquivo maior que 10 MB', () {
      final huge = Uint8List(11 * 1024 * 1024);
      final result = CsvParserService.parse(huge, 'huge.csv');
      expect(result.transactions, isEmpty);
      expect(result.warnings.first, contains('10 MB'));
    });
  });
}
