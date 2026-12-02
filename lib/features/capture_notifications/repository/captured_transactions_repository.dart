import 'dart:async';

import 'package:drift/drift.dart';
import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/features/capture_notifications/models/captured_transaction_model.dart';

/// Repositório de transações capturadas automaticamente.
class CapturedTransactionsRepository {
  final db.AppDatabase _db;

  CapturedTransactionsRepository({db.AppDatabase? database})
      : _db = database ?? db.AppDatabase();

  // ---------------------------------------------------------------- mapping

  CapturedTransaction _toModel(db.PendingCapturedTransaction row) {
    return CapturedTransaction(
      id: row.id,
      source: row.source,
      packageName: row.packageName,
      bankName: row.bankName,
      amount: row.amount,
      description: row.description,
      isExpense: row.isExpense,
      paymentMethod: row.paymentMethod,
      capturedAt: row.capturedAt,
      transactionDate: row.transactionDate,
      rawTitle: row.rawTitle,
      rawText: row.rawText,
      fingerprint: row.fingerprint,
      status: row.status,
    );
  }

  db.PendingCapturedTransactionsCompanion _toCompanion(
    CapturedTransaction model, {
    required bool synced,
  }) {
    return db.PendingCapturedTransactionsCompanion(
      id: Value(model.id),
      source: Value(model.source),
      packageName: Value(model.packageName),
      bankName: Value(model.bankName),
      amount: Value(model.amount),
      description: Value(model.description),
      isExpense: Value(model.isExpense),
      paymentMethod: Value(model.paymentMethod),
      capturedAt: Value(model.capturedAt),
      transactionDate: Value(model.transactionDate),
      rawTitle: Value(model.rawTitle),
      rawText: Value(model.rawText),
      fingerprint: Value(model.fingerprint),
      status: Value(model.status),
    );
  }

  // ---------------------------------------------------------------- reads

  /// Stream de rascunhos pendentes, ordenados do mais recente para o mais antigo.
  Stream<List<CapturedTransaction>> watchPending() {
    final query = _db.select(_db.pendingCapturedTransactions)
      ..where((t) => t.status.equals('pending'))
      ..orderBy([
        (t) => OrderingTerm.desc(t.capturedAt),
      ]);
    return query.watch().map((rows) => rows.map(_toModel).toList());
  }

  /// Lista única de rascunhos pendentes.
  Future<List<CapturedTransaction>> listPending() async {
    final rows = await (_db.select(_db.pendingCapturedTransactions)
          ..where((t) => t.status.equals('pending'))
          ..orderBy([
            (t) => OrderingTerm.desc(t.capturedAt),
          ]))
        .get();
    return rows.map(_toModel).toList();
  }

  /// Stream com a contagem de pendentes.
  Stream<int> watchPendingCount() {
    final countExp = _db.pendingCapturedTransactions.id.count();
    final query = _db.selectOnly(_db.pendingCapturedTransactions)
      ..addColumns([countExp])
      ..where(_db.pendingCapturedTransactions.status.equals('pending'));
    return query.map((row) => row.read(countExp) ?? 0).watchSingle();
  }

  /// Busca um rascunho por id.
  Future<CapturedTransaction?> getById(String id) async {
    final row = await (_db.select(_db.pendingCapturedTransactions)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _toModel(row);
  }

  // ---------------------------------------------------------------- writes

  /// Insere o rascunho apenas se o fingerprint ainda não existir (evita duplicatas).
  Future<CapturedTransaction?> insertIfNew(CapturedTransaction model) async {
    final existing = await (_db.select(_db.pendingCapturedTransactions)
          ..where((t) => t.fingerprint.equals(model.fingerprint)))
        .getSingleOrNull();
    if (existing != null) return null;

    await _db
        .into(_db.pendingCapturedTransactions)
        .insert(_toCompanion(model, synced: false));
    return model;
  }

  /// Marca o rascunho como confirmado.
  Future<void> markConfirmed(String id) async {
    await (_db.update(_db.pendingCapturedTransactions)
          ..where((t) => t.id.equals(id)))
        .write(
      const db.PendingCapturedTransactionsCompanion(
        status: Value('confirmed'),
      ),
    );
  }

  /// Marca o rascunho como descartado.
  Future<void> markDiscarded(String id) async {
    await (_db.update(_db.pendingCapturedTransactions)
          ..where((t) => t.id.equals(id)))
        .write(
      const db.PendingCapturedTransactionsCompanion(
        status: Value('discarded'),
      ),
    );
  }

  /// Remove todos os rascunhos descartados.
  Future<int> clearDiscarded() async {
    return (_db.delete(_db.pendingCapturedTransactions)
          ..where((t) => t.status.equals('discarded')))
        .go();
  }

  /// Remove todos os rascunhos pendentes.
  Future<int> clearPending() async {
    return (_db.delete(_db.pendingCapturedTransactions)
          ..where((t) => t.status.equals('pending')))
        .go();
  }
}
