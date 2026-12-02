import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/features/imports/models/import_models.dart';
import 'package:kuanto_app/features/imports/services/duplicate_detector_service.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';

Transaction _tx({
  required String id,
  required String description,
  required double amount,
  required DateTime date,
  bool isExpense = true,
  bool isInstallment = false,
  int installmentNumber = 1,
  int totalInstallments = 1,
  String? installmentGroupId,
}) {
  return Transaction(
    id: id,
    userId: 'u1',
    description: description,
    amount: amount,
    date: date,
    isExpense: isExpense,
    isInstallment: isInstallment,
    installmentNumber: installmentNumber,
    totalInstallments: totalInstallments,
    installmentGroupId: installmentGroupId,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );
}

ImportedTransaction _imported({
  required String id,
  required String description,
  required double amount,
  required DateTime date,
  bool isExpense = true,
  int? currentInstallment,
  int? totalInstallments,
}) {
  return ImportedTransaction(
    id: id,
    date: date,
    amount: amount,
    isExpense: isExpense,
    rawDescription: description,
    description: description,
    currentInstallment: currentInstallment,
    totalInstallments: totalInstallments,
  );
}

void main() {
  group('DuplicateDetectorService', () {
    test('detecta duplicata simples no banco', () {
      final existing = [
        _tx(
          id: 't1',
          description: 'Supermercado Central',
          amount: 50.0,
          date: DateTime(2026, 11, 15),
        ),
      ];

      final imported = [
        _imported(
          id: 'i1',
          description: 'Supermercado Central',
          amount: 50.0,
          date: DateTime(2026, 11, 16),
        ),
      ];

      final result = DuplicateDetectorService.detectDuplicates(
        imported,
        existing,
      );

      expect(result.first.isDuplicate, isTrue);
      expect(result.first.selected, isFalse);
      expect(result.first.duplicateReason, contains('já cadastrada'));
    });

    test('detecta parcela 4/12 já existente', () {
      final existing = [
        _tx(
          id: 't1',
          description: 'Cama',
          amount: 100.0,
          date: DateTime(2026, 11, 10),
          isInstallment: true,
          installmentNumber: 4,
          totalInstallments: 12,
          installmentGroupId: 'g1',
        ),
      ];

      final imported = [
        _imported(
          id: 'i1',
          description: 'Cama',
          amount: 100.0,
          date: DateTime(2026, 11, 10),
          currentInstallment: 4,
          totalInstallments: 12,
        ),
      ];

      final result = DuplicateDetectorService.detectDuplicates(
        imported,
        existing,
      );

      expect(result.first.isDuplicate, isTrue);
      expect(result.first.duplicateReason, contains('Parcela 4/12'));
    });

    test('detecta próxima fatura 5/12 contra série criada por 4/12', () {
      final existing = [
        _tx(
          id: 't1',
          description: 'Cama',
          amount: 100.0,
          date: DateTime(2026, 11, 10),
          isInstallment: true,
          installmentNumber: 4,
          totalInstallments: 12,
          installmentGroupId: 'g1',
        ),
      ];

      final imported = [
        _imported(
          id: 'i1',
          description: 'Cama',
          amount: 100.0,
          date: DateTime(2026, 12, 10),
          currentInstallment: 5,
          totalInstallments: 12,
        ),
      ];

      final result = DuplicateDetectorService.detectDuplicates(
        imported,
        existing,
      );

      expect(result.first.isDuplicate, isTrue);
      expect(result.first.duplicateReason, contains('Parcela 5/12'));
    });

    test('detecta duplicata dentro do mesmo arquivo', () {
      final imported = [
        _imported(
          id: 'i1',
          description: 'Cama',
          amount: 100.0,
          date: DateTime(2026, 11, 10),
          currentInstallment: 4,
          totalInstallments: 12,
        ),
        _imported(
          id: 'i2',
          description: 'Cama',
          amount: 100.0,
          date: DateTime(2026, 11, 10),
          currentInstallment: 4,
          totalInstallments: 12,
        ),
      ];

      final result = DuplicateDetectorService.detectDuplicates(
        imported,
        const [],
      );

      expect(result[0].isDuplicate, isFalse);
      expect(result[1].isDuplicate, isTrue);
      expect(result[1].duplicateReason, contains('já presente no arquivo'));
    });

    test('não marca como duplicata quando a descrição difere', () {
      final existing = [
        _tx(
          id: 't1',
          description: 'Supermercado Central',
          amount: 50.0,
          date: DateTime(2026, 11, 15),
        ),
      ];

      final imported = [
        _imported(
          id: 'i1',
          description: 'Posto Shell',
          amount: 50.0,
          date: DateTime(2026, 11, 15),
        ),
      ];

      final result = DuplicateDetectorService.detectDuplicates(
        imported,
        existing,
      );

      expect(result.first.isDuplicate, isFalse);
    });
  });
}
