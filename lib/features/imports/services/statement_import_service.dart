import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/categories/models/category_models.dart' as cat;
import 'package:kuanto_app/features/imports/models/import_models.dart';
import 'package:kuanto_app/features/imports/services/category_suggestion_service.dart';
import 'package:kuanto_app/features/imports/services/csv_parser_service.dart';
import 'package:kuanto_app/features/imports/services/duplicate_detector_service.dart';
import 'package:kuanto_app/features/imports/services/installment_description_parser.dart';
import 'package:kuanto_app/features/imports/services/ofx_parser_service.dart';
import 'package:kuanto_app/features/imports/services/pdf_statement_parser_service.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:kuanto_app/features/transactions/repository/transactions_repository.dart';

export 'package:kuanto_app/features/imports/models/import_models.dart'
    show ImportedTransaction, StatementImportResult, ImportSummary;

/// Orchestrates the end-to-end import of OFX/CSV statements.
class StatementImportService {
  StatementImportService({
    required this.repository,
    required this.ref,
    required this.uuid,
  });

  final TransactionsRepository repository;
  final Ref ref;
  final Uuid uuid;

  static String normalizeFileType(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.ofx')) return 'ofx';
    if (lower.endsWith('.csv')) return 'csv';
    if (lower.endsWith('.pdf')) return 'pdf';
    return '';
  }

  /// Parses [bytes] according to the file extension.
  StatementImportResult parseFile(Uint8List bytes, String fileName) {
    final type = normalizeFileType(fileName);
    switch (type) {
      case 'ofx':
        return OfxParserService.parse(bytes, fileName);
      case 'csv':
        return CsvParserService.parse(bytes, fileName);
      case 'pdf':
        return PdfStatementParserService.parse(bytes, fileName);
      default:
        return StatementImportResult(
          fileName: fileName,
          fileType: 'unknown',
          warnings: const ['Formato de arquivo não suportado. Use .ofx, .csv ou .pdf.'],
        );
    }
  }

  /// Detects installments and suggests categories for every transaction in
  /// [result]. [existingTransactions] is used for duplicate detection.
  Future<StatementImportResult> enrich(
    StatementImportResult result, {
    required List<Transaction> existingTransactions,
    required List<cat.Category> categories,
  }) async {
    final enriched = <ImportedTransaction>[];

    for (final tx in result.transactions) {
      var item = tx;

      // Re-parse description to ensure base description is clean.
      final installment = InstallmentDescriptionParser.parse(tx.rawDescription);
      item = item.copyWith(
        description: installment.baseDescription,
        currentInstallment: installment.currentInstallment,
        totalInstallments: installment.totalInstallments,
        expandInstallments:
            installment.hasInstallment ? item.expandInstallments : false,
      );

      // Suggest category.
      final suggested = CategorySuggestionService.suggestCategory(
        description: item.description,
        isExpense: item.isExpense,
        history: existingTransactions,
        availableCategories: categories,
      );
      if (suggested != null) {
        item = item.copyWith(
          suggestedCategoryId: suggested,
          selectedCategoryId: suggested,
        );
      }

      enriched.add(item);
    }

    final deduplicated = DuplicateDetectorService.detectDuplicates(
      enriched,
      existingTransactions,
    );

    return result.copyWith(transactions: deduplicated);
  }

  /// Persists all selected transactions from [result].
  ///
  /// Returns the number of persisted transaction rows (installment expansion
  /// may create more than one database row per imported line).
  Future<int> persist(
    StatementImportResult result, {
    required String userId,
    String? defaultPaymentMethod,
    String? defaultCreditCardId,
  }) async {
    var persistedCount = 0;
    final now = DateTime.now();

    for (final item in result.transactions.where((t) => t.selected)) {
      final paymentMethod = item.paymentMethod.isNotEmpty
          ? item.paymentMethod
          : (defaultPaymentMethod ?? '');
      final creditCardId = item.creditCardId ?? defaultCreditCardId;

      final base = Transaction(
        id: uuid.v4(),
        userId: userId,
        amount: item.amount,
        description: item.description,
        date: item.date,
        categoryId: item.selectedCategoryId ?? item.suggestedCategoryId,
        creditCardId: creditCardId,
        paymentMethod: paymentMethod,
        isExpense: item.isExpense,
        isInstallment: item.hasInstallment,
        installmentNumber: item.currentInstallment ?? 1,
        totalInstallments: item.totalInstallments ?? 1,
        installmentGroupId: item.hasInstallment ? uuid.v4() : null,
        isPaid: true,
        createdAt: now,
        updatedAt: now,
      );

      if (item.hasInstallment && item.expandInstallments) {
        final created = await repository.createInstallmentGroup(
          base: base,
          baseDate: item.date,
          currentInstallment: item.currentInstallment!,
          totalInstallments: item.totalInstallments!,
        );
        persistedCount += created.length;
      } else {
        await repository.createTransaction(base);
        persistedCount += 1;
      }
    }

    _invalidateProviders();
    return persistedCount;
  }

  void _invalidateProviders() {
    ref.invalidate(monthTransactionsProvider);
    ref.invalidate(transactionsListProvider);
    ref.invalidate(monthlyStatsProvider);
    ref.invalidate(recentMonthlyStatsProvider);
  }
}

/// Provider for the import service.
final statementImportServiceProvider = Provider<StatementImportService>((ref) {
  return StatementImportService(
    repository: ref.watch(transactionsRepositoryProvider),
    ref: ref,
    uuid: const Uuid(),
  );
});
