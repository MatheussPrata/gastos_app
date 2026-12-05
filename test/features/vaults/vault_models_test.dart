import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/features/vaults/models/vault_models.dart';

void main() {
  group('Vault model', () {
    test('faz parse do JSON com contribuidores, progresso e estimativa', () {
      final vault = Vault.fromJson({
        'id': 'v1',
        'isShared': true,
        'createdBy': 'u1',
        'name': 'Economia Mensal',
        'periodType': 'monthly',
        'targetAmount': 10000.0,
        'monthlyTarget': 1000.0,
        'totalSaved': 2500.0,
        'entriesCount': 2,
        'averageMonthlyPace': 1250.0,
        'estimatedMonthsToTarget': 6.0,
        'estimatedDaysToTarget': 183,
        'estimatedCompletionDate': '2027-06-05T00:00:00.000Z',
        'contributors': [
          {
            'userId': 'u1',
            'username': 'Matheus',
            'totalDeposited': 1500.0,
            'totalWithdrawn': 0.0,
            'netAmount': 1500.0,
            'percentage': 60.0,
          },
          {
            'userId': 'u2',
            'username': 'Ana',
            'totalDeposited': 1000.0,
            'totalWithdrawn': 0.0,
            'netAmount': 1000.0,
            'percentage': 40.0,
          },
        ],
      });

      expect(vault.isShared, isTrue);
      expect(vault.periodType, VaultPeriodType.monthly);
      expect(vault.progress, closeTo(0.25, 0.001));
      expect(vault.remainingAmount, closeTo(7500.0, 0.01));
      expect(vault.contributors, hasLength(2));
      expect(vault.contributors.first.percentage, 60.0);
      expect(vault.contributors.last.percentage, 40.0);
      expect(vault.formattedEstimation, '~6 meses');
    });

    test('estima corretamente o tempo até a meta', () {
      final now = DateTime.utc(2026, 12, 4);
      final est = Vault.estimateTimeToTarget(
        totalSaved: 2000.0,
        targetAmount: 8000.0,
        firstEntryDate: now.subtract(const Duration(days: 61)),
        now: now,
      );

      expect(est.pace, closeTo(1000.0, 15.0));
      expect(est.months, closeTo(6.0, 0.1));
      expect(est.days, inInclusiveRange(180, 186));
      expect(est.completionDate, isNotNull);
    });

    test('usa meta mensal quando ainda não há aportes', () {
      final est = Vault.estimateTimeToTarget(
        totalSaved: 0.0,
        targetAmount: 6000.0,
        monthlyTarget: 500.0,
        now: DateTime.utc(2026, 12, 4),
      );

      expect(est.pace, 500.0);
      expect(est.months, closeTo(12.0, 0.01));
    });

    test('retorna Meta atingida quando totalSaved >= targetAmount', () {
      const vault = Vault(
        id: 'v2',
        isShared: true,
        createdBy: 'u1',
        name: 'Viagem',
        targetAmount: 3000.0,
        totalSaved: 3200.0,
      );

      expect(vault.isCompleted, isTrue);
      expect(vault.progress, 1.0);
      expect(vault.formattedEstimation, 'Meta atingida!');
    });
  });
}
