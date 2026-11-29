import 'package:gastos_app/features/imports/models/import_models.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart';

/// Detects duplicates between imported transactions and existing database
/// transactions, as well as duplicate installments within the same file.
class DuplicateDetectorService {
  DuplicateDetectorService._();

  static const _amountTolerance = 0.01;
  static const _simpleDateToleranceDays = 2;
  static const _installmentDateToleranceDays = 3;

  /// Runs duplicate detection against [existingTransactions] and marks
  /// duplicate entries inside [imported] as unselected.
  static List<ImportedTransaction> detectDuplicates(
    List<ImportedTransaction> imported,
    List<Transaction> existingTransactions,
  ) {
    final result = List<ImportedTransaction>.from(imported);

    for (var i = 0; i < result.length; i++) {
      final tx = result[i];
      if (tx.isDuplicate) continue;

      final reason = _findDuplicateReason(
        tx,
        result,
        existingTransactions,
        currentIndex: i,
      );

      if (reason != null) {
        result[i] = tx.copyWith(
          isDuplicate: true,
          duplicateReason: reason,
          selected: false,
        );
      }
    }

    return result;
  }

  static String? _findDuplicateReason(
    ImportedTransaction current,
    List<ImportedTransaction> imported,
    List<Transaction> existing, {
    required int currentIndex,
  }) {
    // Check against previously seen rows in the same file first.
    for (var i = 0; i < currentIndex; i++) {
      final other = imported[i];
      if (_isSameFileDuplicate(current, other)) {
        if (current.hasInstallment && other.hasInstallment) {
          return 'Parcela ${current.currentInstallment}/${current.totalInstallments} '
              'já presente no arquivo.';
        }
        return 'Transação já presente no arquivo.';
      }
    }

    // Check against the database.
    for (final other in existing) {
      if (_matchesExisting(current, other)) {
        if (current.hasInstallment) {
          return 'Parcela ${current.currentInstallment}/${current.totalInstallments} '
              'já cadastrada.';
        }
        return 'Transação já cadastrada.';
      }
    }

    return null;
  }

  static bool _isSameFileDuplicate(
    ImportedTransaction a,
    ImportedTransaction b,
  ) {
    if (!_sameDay(a.date, b.date, _simpleDateToleranceDays)) return false;
    if (!_similarDescription(a.description, b.description)) return false;

    final aInstallmentAmount = a.hasInstallment
        ? a.amount / a.totalInstallments!
        : a.amount;
    final bInstallmentAmount = b.hasInstallment
        ? b.amount / b.totalInstallments!
        : b.amount;
    if (!_sameAmount(aInstallmentAmount, bInstallmentAmount)) return false;

    // If both are installments of the same series, they are duplicates.
    if (a.hasInstallment &&
        b.hasInstallment &&
        a.totalInstallments == b.totalInstallments &&
        a.currentInstallment == b.currentInstallment) {
      return true;
    }

    // For non-installments, same amount+date+description is a duplicate.
    if (!a.hasInstallment && !b.hasInstallment) return true;

    return false;
  }

  static bool _matchesExisting(ImportedTransaction imported, Transaction existing) {
    final importedHasInstallment = imported.hasInstallment;
    final existingHasInstallment =
        existing.isInstallment && existing.totalInstallments > 1;

    if (importedHasInstallment && existingHasInstallment) {
      if (!_similarDescription(imported.description, existing.description)) {
        return false;
      }

      // The imported statement may show the total or the installment value.
      // Accept either when matching an existing installment.
      final importedInstallmentAmount =
          imported.amount / imported.totalInstallments!;
      final amountsMatch = _sameAmount(imported.amount, existing.amount) ||
          _sameAmount(importedInstallmentAmount, existing.amount);
      if (!amountsMatch) return false;

      // Same installment series already registered.
      if (imported.totalInstallments == existing.totalInstallments) {
        return true;
      }

      // Same base description, same total and date within tolerance.
      if (imported.totalInstallments == existing.totalInstallments &&
          _sameDay(imported.date, existing.date, _installmentDateToleranceDays)) {
        return true;
      }

      return false;
    }

    if (!_sameAmount(imported.amount, existing.amount)) return false;

    // Simple duplicate: amount + date + similar description.
    if (!_sameDay(imported.date, existing.date, _simpleDateToleranceDays)) {
      return false;
    }

    return _similarDescription(imported.description, existing.description);
  }

  static bool _sameAmount(double a, double b) {
    return (a - b).abs() <= _amountTolerance;
  }

  static bool _sameDay(DateTime a, DateTime b, int toleranceDays) {
    return a.difference(b).inDays.abs() <= toleranceDays;
  }

  static bool _similarDescription(String a, String b) {
    final na = _normalize(a);
    final nb = _normalize(b);
    if (na.isEmpty || nb.isEmpty) return false;
    if (na == nb) return true;
    if (na.contains(nb) || nb.contains(na)) return true;

    final wordsA = na.split(' ').where((w) => w.length > 3).toSet();
    final wordsB = nb.split(' ').where((w) => w.length > 3).toSet();
    return wordsA.intersection(wordsB).isNotEmpty;
  }

  static String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
