import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_app/features/receipts/services/receipt_product_name_normalizer.dart';

void main() {
  group('ReceiptProductNameNormalizer', () {
    const normalizer = ReceiptProductNameNormalizer();

    test('converte para minusculas, trim e colapsa espacos', () {
      expect(
        normalizer.normalize('  COCA COLA  2L  '),
        'coca cola 2l',
      );
    });

    test('remove acentos e diacriticos', () {
      expect(
        normalizer.normalize('AÇÚCAR MASCAVO 1KG'),
        'acucar mascavo 1kg',
      );
      expect(
        normalizer.normalize('Café Premium 500g'),
        'cafe premium 500g',
      );
    });

    test('remove pontuacao excessiva, asteriscos e hifens soltos', () {
      expect(
        normalizer.normalize('*** ARROZ - TIO JOAO ***'),
        'arroz tio joao',
      );
      expect(
        normalizer.normalize('Leite Integral (UHT) - 1L'),
        'leite integral uht 1l',
      );
    });

    test('padroniza unidades de volume', () {
      expect(normalizer.normalize('Coca Cola 1 LT'), 'coca cola 1l');
      expect(normalizer.normalize('Coca Cola 1L'), 'coca cola 1l');
      expect(normalizer.normalize('Coca Cola 1000ML'), 'coca cola 1000ml');
      expect(normalizer.normalize('Coca Cola 2 litros'), 'coca cola 2l');
    });

    test('padroniza unidades de peso', () {
      expect(normalizer.normalize('Arroz 1KG'), 'arroz 1kg');
      expect(normalizer.normalize('Arroz 1 KG'), 'arroz 1kg');
      expect(normalizer.normalize('Arroz 1 quilo'), 'arroz 1kg');
      expect(normalizer.normalize('Feijao 500G'), 'feijao 500g');
      expect(normalizer.normalize('Feijao 500 GR'), 'feijao 500g');
      expect(normalizer.normalize('Feijao 500 gramas'), 'feijao 500g');
    });

    test('mantem unidades de unidade e caixa consistentes', () {
      expect(normalizer.normalize('Detergente 2 UN'), 'detergente 2un');
      expect(normalizer.normalize('Detergente 2 unidades'), 'detergente 2un');
      expect(normalizer.normalize('Suco 1 CX'), 'suco 1cx');
      expect(normalizer.normalize('Suco 1 caixa'), 'suco 1cx');
    });

    test('agrupa variacoes de um mesmo produto', () {
      final names = [
        'Coca-Cola 2L',
        'COCA COLA 2 LT',
        'Coca-Cola * 2L',
        'coca cola 2l',
      ];
      final keys = names.map(normalizer.normalize).toSet();
      expect(keys.length, 1);
    });

    test('displayName retorna versao legivel', () {
      expect(
        normalizer.displayName('coca cola 2l'),
        'Coca Cola 2l',
      );
      expect(
        normalizer.displayName('  *** ARROZ 5KG ***  '),
        'Arroz 5kg',
      );
    });
  });
}
