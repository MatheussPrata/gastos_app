import 'package:flutter_test/flutter_test.dart';

import 'package:kuanto_app/features/insights/services/subscription_detector.dart';
import 'package:kuanto_app/features/recurring/models/recurring_models.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart'
    hide RecurringTransaction;

void main() {
  const detector = SubscriptionDetector();
  final now = DateTime(2026, 11, 15);

  group('SubscriptionDetector - detecção', () {
    test('detecta assinatura em 3 dos últimos 4 meses com variação <= 15%', () {
      final transactions = <Transaction>[
        _expense('Aug', 100, DateTime(2026, 8, 10)),
        _expense('Sep', 112, DateTime(2026, 9, 10)),
        _expense('Oct', 105, DateTime(2026, 10, 10)),
      ];

      final result = detector.detect(
        transactions: transactions,
        activeRecurring: const [],
        now: now,
      );

      expect(result, hasLength(1));
      final subscription = result.single;
      expect(subscription.normalizedKey, 'netflix');
      expect(subscription.suggestedName, 'Netflix');
      expect(subscription.occurrences, 3);
      expect(subscription.averageAmount, closeTo(105.67, 0.01));
      expect(subscription.estimatedDayOfMonth, 10);
      expect(subscription.lastChargeDate, DateTime(2026, 10, 10));
    });

    test('aceita variação absoluta de até R\$ 5', () {
      final transactions = <Transaction>[
        _expense('Aug', 50, DateTime(2026, 8, 5)),
        _expense('Sep', 52, DateTime(2026, 9, 5)),
        _expense('Oct', 50, DateTime(2026, 10, 5)),
      ];

      final result = detector.detect(
        transactions: transactions,
        activeRecurring: const [],
        now: now,
      );

      expect(result, hasLength(1));
      expect(result.single.averageAmount, closeTo(50.67, 0.01));
    });
  });

  group('SubscriptionDetector - normalização pt-BR', () {
    test('ignora acentos, maiúsculas e números de mês/ano', () {
      final transactions = <Transaction>[
        _expense('Aug', 30, DateTime(2026, 8, 10),
            description: 'Assinatura Ação'),
        _expense('Sep', 30, DateTime(2026, 9, 10),
            description: 'ASSINATURA ACAO'),
        _expense('Oct', 30, DateTime(2026, 10, 10),
            description: 'Assinatura Ação 10/2026'),
      ];

      final result = detector.detect(
        transactions: transactions,
        activeRecurring: const [],
        now: now,
      );

      expect(result, hasLength(1));
      expect(result.single.normalizedKey, 'assinatura acao');
      expect(result.single.occurrences, 3);

      expect(
        SubscriptionDetector.normalizeDescription('Streaming Ação 10/2026'),
        'streaming acao',
      );
      expect(
        SubscriptionDetector.normalizeDescription('MARÇO 2026'),
        isEmpty,
      );
      expect(
        SubscriptionDetector.normalizeDescription('Plano   Premium!'),
        'plano premium',
      );
    });
  });

  group('SubscriptionDetector - exclusões', () {
    test('ignora parcelamentos (isInstallment == true)', () {
      final transactions = <Transaction>[
        _expense('Aug', 100, DateTime(2026, 8, 10), isInstallment: true),
        _expense('Sep', 100, DateTime(2026, 9, 10), isInstallment: true),
        _expense('Oct', 100, DateTime(2026, 10, 10), isInstallment: true),
      ];

      final result = detector.detect(
        transactions: transactions,
        activeRecurring: const [],
        now: now,
      );

      expect(result, isEmpty);
    });

    test('exclui assinatura já cadastrada pelo nome normalizado', () {
      final transactions = <Transaction>[
        _expense('Aug', 50, DateTime(2026, 8, 10)),
        _expense('Sep', 50, DateTime(2026, 9, 10)),
        _expense('Oct', 50, DateTime(2026, 10, 10)),
      ];

      final result = detector.detect(
        transactions: transactions,
        activeRecurring: [
          _recurring(description: 'NETFLIX', amount: 50),
        ],
        now: now,
      );

      expect(result, isEmpty);
    });

    test('exclui assinatura já cadastrada por categoria e valor próximo', () {
      final transactions = <Transaction>[
        _expense('Aug', 100, DateTime(2026, 8, 10), categoryId: 'cat-gym'),
        _expense('Sep', 100, DateTime(2026, 9, 10), categoryId: 'cat-gym'),
        _expense('Oct', 100, DateTime(2026, 10, 10), categoryId: 'cat-gym'),
      ];

      final result = detector.detect(
        transactions: transactions,
        activeRecurring: [
          _recurring(
            description: 'Plano Academia',
            amount: 105,
            categoryId: 'cat-gym',
          ),
        ],
        now: now,
      );

      expect(result, isEmpty);
    });

    test('mantém sugestão quando recorrente cadastrada está inativa', () {
      final transactions = <Transaction>[
        _expense('Aug', 50, DateTime(2026, 8, 10)),
        _expense('Sep', 50, DateTime(2026, 9, 10)),
        _expense('Oct', 50, DateTime(2026, 10, 10)),
      ];

      final result = detector.detect(
        transactions: transactions,
        activeRecurring: [
          _recurring(description: 'Netflix', amount: 50, isActive: false),
        ],
        now: now,
      );

      expect(result, hasLength(1));
      expect(result.single.normalizedKey, 'netflix');
    });
  });
}

Transaction _expense(
  String id,
  double amount,
  DateTime date, {
  String description = 'Netflix',
  String? categoryId,
  bool isInstallment = false,
}) {
  return Transaction(
    id: 'tx-$id',
    userId: 'user-1',
    amount: amount,
    description: description,
    date: date,
    categoryId: categoryId,
    isInstallment: isInstallment,
    createdAt: date,
    updatedAt: date,
  );
}

RecurringTransaction _recurring({
  required String description,
  required double amount,
  String? categoryId,
  bool isActive = true,
}) {
  return RecurringTransaction(
    id: 'rec-$description',
    userId: 'user-1',
    description: description,
    amount: amount,
    type: 'expense',
    categoryId: categoryId,
    frequency: 'monthly',
    dayOfMonth: 10,
    startDate: DateTime(2026, 1, 1),
    isActive: isActive,
    nextDueDate: DateTime(2026, 12, 10),
    createdAt: DateTime(2026, 1, 1),
  );
}
