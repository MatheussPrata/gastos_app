import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/features/categories/models/category_models.dart'
    as cat;
import 'package:kuanto_app/features/credit_cards/models/credit_card_model.dart';
import 'package:kuanto_app/features/quick_entry/services/natural_language_parser.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';

void main() {
  final baseDate = DateTime(2026, 11, 15);
  final parser = NaturalLanguageParser(now: baseDate);

  const nubank = CreditCardItem(
    id: 'card-nubank',
    name: 'Nubank',
    color: 0xFF820AD1,
  );
  const inter = CreditCardItem(
    id: 'card-inter',
    name: 'Inter',
    color: 0xFFFF7A00,
  );

  const categories = [
    cat.Category(
      id: 'cat-food',
      name: 'Alimentação',
      color: 0xFFFF6B6B,
      icon: 'restaurant',
      isDefault: true,
    ),
    cat.Category(
      id: 'cat-transport',
      name: 'Transporte',
      color: 0xFF4ECDC4,
      icon: 'directions_bus',
    ),
    cat.Category(
      id: 'cat-health',
      name: 'Saúde',
      color: 0xFFFF8E8E,
      icon: 'local_hospital',
    ),
    cat.Category(
      id: 'cat-salary',
      name: 'Salário',
      color: 0xFF43A047,
      icon: 'payments',
      isDefault: true,
      isExpenseDefault: false,
    ),
  ];

  group('NaturalLanguageParser', () {
    test('extrai valor com vírgula e descrição limpa', () {
      final result = parser.parse(
        'Almoço 38,50 no Nubank',
        cards: const [nubank],
        categories: categories,
      );

      expect(result.amount, 38.5);
      expect(result.description, 'Almoço');
      expect(result.isExpense, isTrue);
      expect(result.paymentMethod, PaymentMethods.creditCard);
      expect(result.matchedCardId, 'card-nubank');
      expect(result.matchedCardName, 'Nubank');
      expect(result.suggestedCategoryId, 'cat-food');
      expect(result.confidence, greaterThan(0.5));
    });

    test(r'extrai valor com R$ e milhar', () {
      final result = parser.parse(
        r'Paguei R$ 1.250,00 de aluguel dia 5',
        categories: categories,
      );

      expect(result.amount, 1250);
      expect(result.description, 'Aluguel');
      expect(result.isExpense, isTrue);
      expect(result.date.day, 5);
    });

    test('interpreta número inteiro como reais inteiros', () {
      final result = parser.parse(
        '1500 de supermercado',
        categories: categories,
      );

      expect(result.amount, 1500);
      expect(result.description, 'Supermercado');
    });

    test('detecta palavra reais e categoria transporte', () {
      final result = parser.parse(
        '45 reais de uber ontem',
        categories: categories,
      );

      expect(result.amount, 45);
      expect(result.description, 'Uber');
      expect(result.suggestedCategoryId, 'cat-transport');
      expect(result.date.day, baseDate.day - 1);
    });

    test('interpreta ponto como decimal para valores pequenos', () {
      final result = parser.parse(
        'Cafezinho 12.50',
        categories: categories,
      );

      expect(result.amount, 12.5);
      expect(result.description, 'Cafezinho');
    });

    test('detecta receita por salário', () {
      final result = parser.parse(
        'Recebi salário de 5000 no pix',
        categories: categories,
      );

      expect(result.amount, 5000);
      expect(result.isExpense, isFalse);
      expect(result.paymentMethod, PaymentMethods.pix);
      expect(result.suggestedCategoryId, 'cat-salary');
    });

    test('detecta receita por freelance e data hoje', () {
      final result = parser.parse(
        'Freelance de 2300 recebido hoje',
        categories: categories,
      );

      expect(result.amount, 2300);
      expect(result.isExpense, isFalse);
      expect(result.date.day, baseDate.day);
      expect(result.suggestedCategoryName, 'Salário');
    });

    test('detecta data relativa anteontem e pagamento débito', () {
      final result = parser.parse(
        'Farmácia 89,90 no débito anteontem',
        categories: categories,
      );

      expect(result.amount, 89.9);
      expect(result.description, 'Farmácia');
      expect(result.paymentMethod, PaymentMethods.debitCard);
      expect(result.date.day, baseDate.day - 2);
      expect(result.suggestedCategoryId, 'cat-health');
    });

    test('detecta data no formato dd/mm/yyyy', () {
      final result = parser.parse(
        'Gasolina 200 no cartão inter 10/12/2026',
        cards: const [inter],
        categories: categories,
      );

      expect(result.amount, 200);
      expect(result.description, 'Gasolina');
      expect(result.date, DateTime(2026, 12, 10));
      expect(result.matchedCardId, 'card-inter');
      expect(result.paymentMethod, PaymentMethods.creditCard);
    });

    test('detecta pix recebido como receita', () {
      final result = parser.parse(
        'Pix recebido de 350 reais do João',
        categories: categories,
      );

      expect(result.amount, 350);
      expect(result.isExpense, isFalse);
      expect(result.paymentMethod, PaymentMethods.pix);
    });

    test('detecta boleto e mantém descrição capitalizada', () {
      final result = parser.parse(
        'Conta de luz 145,67 boleto',
        categories: categories,
      );

      expect(result.amount, 145.67);
      expect(result.description, 'Conta Luz');
      expect(result.paymentMethod, PaymentMethods.boleto);
    });

    test('sugere categoria pelo histórico de transações', () {
      final history = [
        Transaction(
          id: 'tx-1',
          userId: 'u1',
          amount: 60,
          description: 'Dentista particular',
          date: baseDate,
          categoryId: 'cat-health',
          paymentMethod: PaymentMethods.money,
          createdAt: baseDate,
          updatedAt: baseDate,
        ),
      ];

      final result = parser.parse(
        'Dentista 300',
        categories: categories,
        history: history,
      );

      expect(result.description, 'Dentista');
      expect(result.suggestedCategoryId, 'cat-health');
    });

    test('retorna valores padrão para texto inválido', () {
      final result = parser.parse('qualquer coisa sem valor');

      expect(result.amount, 0);
      expect(result.confidence, lessThan(0.5));
      expect(result.description.isNotEmpty, isTrue);
    });

    test('detecta transferência como pix e data relativa ontem', () {
      final result = parser.parse(
        'Transferência de 500 para o Pedro ontem',
        categories: categories,
      );

      expect(result.amount, 500);
      expect(result.isExpense, isTrue);
      expect(result.paymentMethod, PaymentMethods.pix);
      expect(result.date.day, baseDate.day - 1);
    });

    test('match de categoria por nome exato no texto', () {
      final result = parser.parse(
        'Gastei 80 com Transporte hoje',
        categories: categories,
      );

      expect(result.amount, 80);
      expect(result.suggestedCategoryId, 'cat-transport');
    });

    test('extrai valor e cartão do exemplo do app', () {
      final result = parser.parse(
        'Almoço 38,50 no Nubank',
        categories: categories,
        cards: [
          CreditCardItem(
            id: 'card-nubank',
            name: 'Nubank',
            color: 0xFF820AD1,
            limitAmount: 1000,
            closingDay: 10,
            dueDay: 15,
          ),
        ],
      );

      expect(result.amount, 38.5);
      expect(result.description, 'Almoço');
      expect(result.matchedCardName, 'Nubank');
      expect(result.suggestedCategoryId, 'cat-food');
    });
  });
}
