import 'dart:async';

import 'package:drift/drift.dart';

import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/sync/sync_service.dart';
import 'package:kuanto_app/features/credit_cards/utils/credit_card_cycle_helper.dart';
import 'package:kuanto_app/features/home_widgets/services/home_widget_service.dart';

/// Result of advancing credit-card installments to an earlier invoice cycle.
class AdvanceInstallmentResult {
  const AdvanceInstallmentResult({
    required this.advancedCount,
    required this.updatedTransactionIds,
    required this.totalAdvancedAmount,
  });

  final int advancedCount;
  final List<String> updatedTransactionIds;
  final double totalAdvancedAmount;
}

/// Service for advancing future credit-card installments into the invoice
/// cycle of a target month.
class CreditCardInstallmentAdvanceService {
  CreditCardInstallmentAdvanceService({
    db.AppDatabase? database,
    SyncService? syncService,
  })  : _db = database ?? db.AppDatabase(),
        _sync = syncService ?? SyncService();

  final db.AppDatabase _db;
  final SyncService _sync;

  /// Returns future installments of [installmentGroupId] whose current date
  /// falls in invoice cycles after [targetInvoiceMonth].
  Future<List<db.Transaction>> getAdvanceableInstallments(
    String installmentGroupId, {
    required DateTime targetInvoiceMonth,
    required int closingDay,
  }) async {
    final query = _db.select(_db.transactions)
      ..where((t) => t.installmentGroupId.equals(installmentGroupId))
      ..orderBy([(t) => OrderingTerm.asc(t.installmentNumber)]);

    final rows = await query.get();
    final normalizedTarget = DateTime(
      targetInvoiceMonth.year,
      targetInvoiceMonth.month,
      1,
    );

    return rows.where((tx) {
      final invoiceMonth = CreditCardCycleHelper.invoiceMonthForDate(
        tx.date,
        closingDay,
      );
      return invoiceMonth.isAfter(normalizedTarget);
    }).toList();
  }

  /// Moves the next [count] future installments of [installmentGroupId] into
  /// the invoice cycle of [targetInvoiceMonth].
  Future<AdvanceInstallmentResult> advanceInstallments({
    required String installmentGroupId,
    required int count,
    required DateTime targetInvoiceMonth,
    required int closingDay,
  }) async {
    final futureInstallments = await getAdvanceableInstallments(
      installmentGroupId,
      targetInvoiceMonth: targetInvoiceMonth,
      closingDay: closingDay,
    );

    final toAdvance = futureInstallments.take(count).toList();
    final updatedIds = <String>[];
    var totalAdvanced = 0.0;
    final now = DateTime.now();

    final range = CreditCardCycleHelper.invoiceDateRange(
      invoiceMonth: DateTime(
        targetInvoiceMonth.year,
        targetInvoiceMonth.month,
        1,
      ),
      closingDay: closingDay,
    );

    for (final tx in toAdvance) {
      final newDate = _dateWithinCycle(
        original: tx.date,
        range: range,
      );

      await (_db.update(_db.transactions)..where((t) => t.id.equals(tx.id)))
          .write(db.TransactionsCompanion(
        date: Value(newDate),
        isSynced: const Value(false),
        updatedAt: Value(now),
      ));

      updatedIds.add(tx.id);
      totalAdvanced += tx.amount;
    }

    unawaited(_sync.push());
    HomeWidgetService.instance.scheduleSync();

    return AdvanceInstallmentResult(
      advancedCount: updatedIds.length,
      updatedTransactionIds: updatedIds,
      totalAdvancedAmount: totalAdvanced,
    );
  }

  /// Returns a date inside [range] preserving the original day when possible.
  DateTime _dateWithinCycle({
    required DateTime original,
    required ({DateTime start, DateTime end}) range,
  }) {
    final daysInMonth = DateTime(range.end.year, range.end.month + 1, 0).day;
    final targetDay = original.day > daysInMonth ? daysInMonth : original.day;

    var candidate = DateTime(
      range.end.year,
      range.end.month,
      targetDay,
      original.hour,
      original.minute,
      original.second,
      original.millisecond,
    );

    if (candidate.isBefore(range.start)) {
      candidate = range.start;
    } else if (candidate.isAfter(range.end)) {
      candidate = range.end;
    }

    return candidate;
  }
}
