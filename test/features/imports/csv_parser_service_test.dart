import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_app/features/imports/services/csv_parser_service.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart';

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

    test('parse CSV do Mercado Pago CONTA com metadados e ISO 8601', () {
      final csv = '''INITIAL_BALANCE;1500,00

RELEASE_DATE;TRANSACTION_TYPE;REFERENCE_ID;TRANSACTION_NET_AMOUNT;PARTIAL_BALANCE
2026-11-10T14:30:00-03:00;Pix enviado;REF1;-250,50;1249,50
15-11-2026;Pix recebido;REF2;1200,00;2449,50'''
          .replaceAll('\n', '\r\n');

      final result = CsvParserService.parse(
        Uint8List.fromList(utf8.encode(csv)),
        'mercado_pago_conta.csv',
      );

      expect(result.detectedBank, 'Mercado Pago');
      expect(result.transactions.length, 2);

      expect(
        result.transactions[0].date,
        DateTime(2026, 11, 10, 14, 30),
      );
      expect(result.transactions[0].amount, 250.5);
      expect(result.transactions[0].isExpense, isTrue);
      expect(result.transactions[0].rawDescription, 'Pix enviado');
      expect(result.transactions[0].paymentMethod, '');

      expect(result.transactions[1].date, DateTime(2026, 11, 15));
      expect(result.transactions[1].amount, 1200.0);
      expect(result.transactions[1].isExpense, isFalse);
      expect(result.transactions[1].rawDescription, 'Pix recebido');
    });

    test('parse CSV da fatura Nubank com category/title/amount', () {
      final csv = '''date,category,title,amount
2026-11-15,supermarket,Supermercado Extra,150.90
2026-11-14,salary,Salário,-150.90'''
          .replaceAll('\n', '\r\n');

      final result = CsvParserService.parse(
        Uint8List.fromList(utf8.encode(csv)),
        'nubank_fatura.csv',
      );

      expect(result.detectedBank, 'Nubank');
      expect(result.transactions.length, 2);

      final expense = result.transactions[0];
      expect(expense.date, DateTime(2026, 11, 15));
      expect(expense.amount, 150.9);
      expect(expense.isExpense, isTrue);
      expect(expense.paymentMethod, PaymentMethods.creditCard);
      expect(expense.rawDescription, 'Supermercado Extra');

      final income = result.transactions[1];
      expect(income.date, DateTime(2026, 11, 14));
      expect(income.amount, 150.9);
      expect(income.isExpense, isFalse);
      expect(income.paymentMethod, PaymentMethods.creditCard);
    });

    test('parse CSV da conta Nubank com Data/Valor/Identificador/Descrição', () {
      final csv = '''Data,Valor,Identificador,Descrição
2026-11-15,-50.00,ref1,Supermercado Central
2026-11-14,300.00,ref2,Salário'''
          .replaceAll('\n', '\r\n');

      final result = CsvParserService.parse(
        Uint8List.fromList(utf8.encode(csv)),
        'nubank_conta.csv',
      );

      expect(result.detectedBank, 'Nubank');
      expect(result.transactions.length, 2);

      expect(result.transactions[0].amount, 50.0);
      expect(result.transactions[0].isExpense, isTrue);
      expect(result.transactions[0].rawDescription, 'Supermercado Central');

      expect(result.transactions[1].amount, 300.0);
      expect(result.transactions[1].isExpense, isFalse);
      expect(result.transactions[1].rawDescription, 'Salário');
    });

    test('parse CSV da conta Inter com metadados no topo', () {
      final csv = '''Extrato de Conta Corrente
Banco Inter
Período: 01/11/2026 a 30/11/2026
Saldo anterior: R\$ 1.000,00
Data Lançamento;Data Movimento;Histórico;Descrição;Valor;Saldo
05/11/2026;05/11/2026;Pix enviado;Fulano;-150,00;850,00
10/11/2026;10/11/2026;Pix recebido;Empresa;1.200,00;2.050,00'''
          .replaceAll('\n', '\r\n');

      final result = CsvParserService.parse(
        Uint8List.fromList(utf8.encode(csv)),
        'inter_conta.csv',
      );

      expect(result.detectedBank, 'Inter');
      expect(result.transactions.length, 2);

      expect(result.transactions[0].date, DateTime(2026, 11, 5));
      expect(result.transactions[0].amount, 150.0);
      expect(result.transactions[0].isExpense, isTrue);
      expect(result.transactions[0].rawDescription, 'Pix enviado - Fulano');

      expect(result.transactions[1].date, DateTime(2026, 11, 10));
      expect(result.transactions[1].amount, 1200.0);
      expect(result.transactions[1].isExpense, isFalse);
      expect(result.transactions[1].rawDescription, 'Pix recebido - Empresa');
    });

    test('parse CSV da conta C6 Bank com coluna Tipo D/C', () {
      final csv = '''Data,Categoria,Descrição,Valor,Tipo
2026-11-05,Transferência,Pix enviado,50.00,D
2026-11-10,Recebimento,Pix recebido Juliana,1500.00,C'''
          .replaceAll('\n', '\r\n');

      final result = CsvParserService.parse(
        Uint8List.fromList(utf8.encode(csv)),
        'c6_conta.csv',
      );

      expect(result.detectedBank, 'C6 Bank');
      expect(result.transactions.length, 2);

      expect(result.transactions[0].amount, 50.0);
      expect(result.transactions[0].isExpense, isTrue);
      expect(result.transactions[0].rawDescription, 'Pix enviado');

      expect(result.transactions[1].amount, 1500.0);
      expect(result.transactions[1].isExpense, isFalse);
      expect(result.transactions[1].rawDescription, 'Pix recebido Juliana');
    });

    test('ignora movimentações internas de caixinhas, cofrinhos e reservas', () {
      final csv = '''Data,Valor,Identificador,Descrição
2026-11-10,250.00,id-1,Pix recebido Maria
2026-11-11,300.00,id-2,Dinheiro retirado de Caixinha Viagem
2026-11-12,-100.00,id-3,Guardar dinheiro no Cofrinho
2026-11-13,50.00,id-4,Retirada da reserva
2026-11-14,-40.00,id-5,Pix enviado Padaria'''
          .replaceAll('\n', '\r\n');

      final result = CsvParserService.parse(
        Uint8List.fromList(utf8.encode(csv)),
        'nubank_conta_caixinhas.csv',
      );

      expect(result.transactions.length, 2);
      expect(result.transactions[0].amount, 250.0);
      expect(result.transactions[0].isExpense, isFalse);
      expect(result.transactions[1].amount, 40.0);
      expect(result.transactions[1].isExpense, isTrue);
    });
  });
}
