import 'package:freezed_annotation/freezed_annotation.dart';

part 'import_models.freezed.dart';

/// Represents a single transaction read from an imported bank statement
/// before it is persisted to the local database.
@freezed
class ImportedTransaction with _$ImportedTransaction {
  const factory ImportedTransaction({
    required String id,
    required DateTime date,
    required double amount,
    @Default(true) bool isExpense,
    required String rawDescription,
    required String description,
    String? fitId,
    int? currentInstallment,
    int? totalInstallments,
    @Default(true) bool expandInstallments,
    String? suggestedCategoryId,
    String? selectedCategoryId,
    @Default('') String paymentMethod,
    String? creditCardId,
    @Default(false) bool isDuplicate,
    String? duplicateReason,
    String? matchedTransactionId,
    @Default(true) bool selected,
  }) = _ImportedTransaction;
}

/// Result of parsing a statement file (OFX or CSV).
@freezed
class StatementImportResult with _$StatementImportResult {
  const factory StatementImportResult({
    required String fileName,
    required String fileType,
    String? detectedBank,
    @Default(<ImportedTransaction>[]) List<ImportedTransaction> transactions,
    @Default(<String>[]) List<String> warnings,
  }) = _StatementImportResult;
}

/// Summary used by the UI after parsing and before importing.
@freezed
class ImportSummary with _$ImportSummary {
  const factory ImportSummary({
    required int totalRead,
    required int newCount,
    required int duplicateCount,
    required int installmentCount,
  }) = _ImportSummary;
}

extension ImportedTransactionX on ImportedTransaction {
  bool get hasInstallment =>
      currentInstallment != null &&
      totalInstallments != null &&
      totalInstallments! >= 2;
}
