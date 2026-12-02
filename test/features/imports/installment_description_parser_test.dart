import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/features/imports/services/installment_description_parser.dart';

void main() {
  group('InstallmentDescriptionParser', () {
    test('extrai parcela do formato "Cama 4/12"', () {
      final result = InstallmentDescriptionParser.parse('Cama 4/12');
      expect(result.baseDescription, 'Cama');
      expect(result.currentInstallment, 4);
      expect(result.totalInstallments, 12);
    });

    test('extrai parcela com zero à esquerda "LOJA X 04/12"', () {
      final result = InstallmentDescriptionParser.parse('LOJA X 04/12');
      expect(result.baseDescription, 'LOJA X');
      expect(result.currentInstallment, 4);
      expect(result.totalInstallments, 12);
    });

    test('extrai parcela com marcador PARC "CAMA - PARC 4/12"', () {
      final result = InstallmentDescriptionParser.parse('CAMA - PARC 4/12');
      expect(result.baseDescription, 'CAMA');
      expect(result.currentInstallment, 4);
      expect(result.totalInstallments, 12);
    });

    test('extrai parcela entre parênteses "Cama (4/12)"', () {
      final result = InstallmentDescriptionParser.parse('Cama (4/12)');
      expect(result.baseDescription, 'Cama');
      expect(result.currentInstallment, 4);
      expect(result.totalInstallments, 12);
    });

    test('extrai parcela por extenso "Cama Parcela 4 de 12"', () {
      final result = InstallmentDescriptionParser.parse('Cama Parcela 4 de 12');
      expect(result.baseDescription, 'Cama');
      expect(result.currentInstallment, 4);
      expect(result.totalInstallments, 12);
    });

    test('extrai parcela por extenso curto "Cama 4 de 12"', () {
      final result = InstallmentDescriptionParser.parse('Cama 4 de 12');
      expect(result.baseDescription, 'Cama');
      expect(result.currentInstallment, 4);
      expect(result.totalInstallments, 12);
    });

    test('mantém descrição original quando não há parcela', () {
      final result = InstallmentDescriptionParser.parse('Supermercado Central');
      expect(result.baseDescription, 'Supermercado Central');
      expect(result.hasInstallment, isFalse);
    });

    test('não confunde data "Compra 15/03/2026" com parcela', () {
      final result = InstallmentDescriptionParser.parse('Compra 15/03/2026');
      expect(result.baseDescription, 'Compra 15 03 2026');
      expect(result.hasInstallment, isFalse);
    });

    test('não confunde data curta "Pagamento 15/03" com parcela', () {
      final result = InstallmentDescriptionParser.parse('Pagamento 15/03');
      expect(result.baseDescription, 'Pagamento 15 03');
      expect(result.hasInstallment, isFalse);
    });

    test('ignora parcela inválida "Cama 13/12"', () {
      final result = InstallmentDescriptionParser.parse('Cama 13/12');
      expect(result.hasInstallment, isFalse);
    });

    test('ignora total menor que 2 "Cama 1/1"', () {
      final result = InstallmentDescriptionParser.parse('Cama 1/1');
      expect(result.hasInstallment, isFalse);
    });

    test('ignora total acima do limite "Cama 4/120"', () {
      final result = InstallmentDescriptionParser.parse('Cama 4/120');
      expect(result.hasInstallment, isFalse);
    });
  });
}
