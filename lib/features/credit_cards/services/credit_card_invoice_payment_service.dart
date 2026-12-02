import 'dart:async';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/sync/sync_service.dart';
import 'package:kuanto_app/features/credit_cards/repository/credit_cards_repository.dart';
import 'package:kuanto_app/features/home_widgets/services/home_widget_service.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';

/// Service that marks a credit-card invoice as paid and optionally creates
/// the corresponding payment transaction in the statement.
class CreditCardInvoicePaymentService {
  CreditCardInvoicePaymentService({
    db.AppDatabase? database,
    CreditCardsRepository? creditCardsRepository,
    SyncService? syncService,
    Uuid? uuid,
  })  : _db = database ?? db.AppDatabase(),
        _creditCardsRepository =
            creditCardsRepository ?? CreditCardsRepository(database: database),
        _sync = syncService ?? SyncService(),
        _uuid = uuid ?? const Uuid();

  final db.AppDatabase _db;
  final CreditCardsRepository _creditCardsRepository;
  final SyncService _sync;
  final Uuid _uuid;

  static const String _settingsPrefix = 'card_invoice_payment_tx_';

  /// Builds the AppSettings key used to link a generated payment transaction
  /// to a card invoice. Matches the key expected by
  /// [MonthlySpendingForecastService].
  static String settingsKey(String cardId, DateTime month) {
    return '${_settingsPrefix}${cardId}_${month.year}_${month.month}';
  }

  /// Deterministic transaction id for the invoice payment (UUID v5).
  String _paymentTransactionId(String cardId, DateTime month) {
    return _uuid.v5(
      Namespace.url.value,
      'card-invoice-payment:$cardId:${month.year}:${month.month}',
    );
  }

  /// Returns the id of the payment transaction linked to the invoice, if any.
  Future<String?> getLinkedPaymentTransactionId(
    String cardId,
    DateTime month,
  ) async {
    final key = settingsKey(cardId, month);
    final row = await (_db.select(_db.appSettings)
          ..where((s) => s.key.equals(key)))
        .getSingleOrNull();
    final value = row?.value.trim();
    return value?.isNotEmpty == true ? value : null;
  }

  /// Marks the invoice as paid and, if requested, creates/updates the matching
  /// payment transaction.
  Future<void> markInvoicePaid({
    required String cardId,
    required String cardName,
    required DateTime month,
    required double amount,
    required bool generateTransaction,
    String paymentMethod = 'Pix',
  }) async {
    await _creditCardsRepository.setInvoicePaid(cardId, month, true);

    if (generateTransaction && amount > 0) {
      final transactionId = _paymentTransactionId(cardId, month);
      final existing = await (_db.select(_db.transactions)
            ..where((t) => t.id.equals(transactionId)))
          .getSingleOrNull();

      final now = DateTime.now();
      final userId = existing?.userId ?? await _sync.currentUserId();
      final date = await _dueDateForMonth(cardId, month);
      final categoryId = await _resolveCreditCardCategoryId();

      final transaction = Transaction(
        id: transactionId,
        userId: userId,
        amount: amount,
        description: 'Fatura $cardName (${_monthYearLabel(month)})',
        date: date,
        categoryId: categoryId,
        paymentMethod: paymentMethod,
        isExpense: true,
        isPaid: true,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
      );

      await _db
          .into(_db.transactions)
          .insertOnConflictUpdate(_toCompanion(transaction));
      await _sync.clearTombstone('transaction', transactionId);

      final key = settingsKey(cardId, month);
      await _db.into(_db.appSettings).insertOnConflictUpdate(
            db.AppSettingsCompanion(
              key: Value(key),
              value: Value(transactionId),
              isSynced: const Value(false),
            ),
          );
      await _sync.clearTombstone('app_setting', key);
    }

    unawaited(_sync.push());
    HomeWidgetService.instance.scheduleSync();
  }

  /// Unmarks the invoice as paid and optionally deletes the linked payment
  /// transaction.
  Future<void> unmarkInvoicePaid({
    required String cardId,
    required DateTime month,
    bool deleteLinkedTransaction = true,
  }) async {
    await _creditCardsRepository.setInvoicePaid(cardId, month, false);

    final key = settingsKey(cardId, month);
    final transactionId = await getLinkedPaymentTransactionId(cardId, month);

    if (deleteLinkedTransaction && transactionId != null) {
      await (_db.delete(_db.transactions)
            ..where((t) => t.id.equals(transactionId)))
          .go();
      await _sync.tombstone('transaction', transactionId);

      await (_db.delete(_db.appSettings)..where((s) => s.key.equals(key))).go();
      await _sync.tombstone('app_setting', key);
    }

    unawaited(_sync.push());
    HomeWidgetService.instance.scheduleSync();
  }

  db.TransactionsCompanion _toCompanion(Transaction t) {
    return db.TransactionsCompanion(
      id: Value(t.id),
      userId: Value(t.userId),
      amount: Value(t.amount),
      description: Value(t.description),
      date: Value(t.date),
      categoryId: Value(t.categoryId),
      paymentMethod: Value(t.paymentMethod),
      isExpense: Value(t.isExpense),
      isPaid: Value(t.isPaid),
      createdAt: Value(t.createdAt),
      updatedAt: Value(t.updatedAt),
      isSynced: const Value(false),
    );
  }

  Future<String?> _resolveCreditCardCategoryId() async {
    final categories = await _db.select(_db.categories).get();
    for (final c in categories) {
      if (c.name.toLowerCase().contains('cartão') ||
          c.name.toLowerCase().contains('cartao') ||
          c.name.toLowerCase().contains('crédito')) {
        return c.id;
      }
    }
    return null;
  }

  Future<DateTime> _dueDateForMonth(String cardId, DateTime month) async {
    final card = await _creditCardsRepository.getCreditCardById(cardId);
    final dueDay = card?.dueDay ?? 31;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final day = dueDay.clamp(1, daysInMonth);
    return DateTime(month.year, month.month, day);
  }

  String _monthYearLabel(DateTime month) {
    final m = month.month.toString().padLeft(2, '0');
    return '$m/${month.year}';
  }
}
