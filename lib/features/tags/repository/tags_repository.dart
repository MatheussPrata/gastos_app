import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:gastos_app/core/database/app_database.dart' as db;
import 'package:gastos_app/core/sync/sync_service.dart';
import 'package:gastos_app/features/tags/models/tag_models.dart';

final tagsRepositoryProvider = Provider<TagsRepository>((ref) {
  return TagsRepository();
});

/// CRUD de tags/centros de custo/viagens no banco local, offline-first.
class TagsRepository {
  TagsRepository({
    db.AppDatabase? database,
    SyncService? syncService,
  })  : _db = database ?? db.AppDatabase(),
        _sync = syncService ?? SyncService();

  final db.AppDatabase _db;
  final SyncService _sync;
  final Uuid _uuid = const Uuid();

  // ---------------------------------------------------------------- mapping

  TagModel _toModel(db.Tag t) => TagModel(
        id: t.id,
        userId: t.userId,
        name: t.name,
        color: t.color,
        icon: t.icon,
        kind: t.kind,
        startDate: t.startDate,
        endDate: t.endDate,
        isArchived: t.isArchived,
        createdAt: t.createdAt,
        updatedAt: t.updatedAt,
        isSynced: t.isSynced,
      );

  db.TagsCompanion _toCompanion(TagModel t, {required bool synced}) {
    return db.TagsCompanion(
      id: Value(t.id),
      userId: Value(t.userId),
      name: Value(t.name),
      color: Value(t.color),
      icon: Value(t.icon),
      kind: Value(t.kind),
      startDate: Value(t.startDate),
      endDate: Value(t.endDate),
      isArchived: Value(t.isArchived),
      createdAt: Value(t.createdAt),
      updatedAt: Value(t.updatedAt),
      isSynced: Value(synced),
    );
  }

  // ------------------------------------------------------------------ reads

  Future<List<TagModel>> getTags({bool includeArchived = false}) async {
    final query = _db.select(_db.tags);
    if (!includeArchived) {
      query.where((t) => t.isArchived.equals(false));
    }
    query.orderBy([
      (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
    ]);
    final rows = await query.get();
    return rows.map(_toModel).toList();
  }

  Future<TagModel?> getTagById(String id) async {
    final row = await (_db.select(_db.tags)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _toModel(row);
  }

  // ---------------------------------------------------------------- writes

  Future<TagModel> createTag({
    required String name,
    String? id,
    String? userId,
    int color = 0xFF2D9CDB,
    String icon = 'sell',
    String kind = 'tag',
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final tagId = id ?? _uuid.v4();
    final now = DateTime.now();
    final resolvedUserId = (userId != null && userId.isNotEmpty)
        ? userId
        : await _sync.currentUserId();

    final tag = TagModel(
      id: tagId,
      userId: resolvedUserId,
      name: name,
      color: color,
      icon: icon,
      kind: kind,
      startDate: startDate,
      endDate: endDate,
      createdAt: now,
      updatedAt: now,
    );

    await _db.into(_db.tags).insert(_toCompanion(tag, synced: false));
    await _sync.clearTombstone('tag', tagId);
    unawaited(_sync.push());
    return tag;
  }

  Future<TagModel> updateTag(TagModel tag) async {
    final updated = tag.copyWith(updatedAt: DateTime.now(), isSynced: false);
    await _db.update(_db.tags).replace(_toCompanion(updated, synced: false));
    await _sync.clearTombstone('tag', tag.id);
    unawaited(_sync.push());
    return updated;
  }

  Future<void> setArchived(String id, {required bool archived}) async {
    await (_db.update(_db.tags)..where((t) => t.id.equals(id))).write(
      db.TagsCompanion(
        isArchived: Value(archived),
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
      ),
    );
    await _sync.clearTombstone('tag', id);
    unawaited(_sync.push());
  }

  Future<void> deleteTag(String id) async {
    await (_db.delete(_db.tags)..where((t) => t.id.equals(id))).go();

    final now = DateTime.now();
    await (_db.update(_db.transactions)..where((t) => t.tagId.equals(id)))
        .write(
      db.TransactionsCompanion(
        tagId: const Value(null),
        updatedAt: Value(now),
        isSynced: const Value(false),
      ),
    );

    await _sync.tombstone('tag', id);
    unawaited(_sync.push());
  }

  // ----------------------------------------------------------------- stats

  Future<List<TagSummary>> getTagSummaries({
    bool includeArchived = false,
  }) async {
    final tags = await getTags(includeArchived: includeArchived);
    if (tags.isEmpty) return const [];

    final rows = await (_db.select(_db.transactions)
          ..where((t) => t.tagId.isNotNull()))
        .get();
    final categories = await _db.select(_db.categories).get();
    final categoryNames = {for (final c in categories) c.id: c.name};

    final byTag = <String, List<db.Transaction>>{};
    for (final row in rows) {
      final tagId = row.tagId;
      if (tagId == null) continue;
      byTag.putIfAbsent(tagId, () => []).add(row);
    }

    return tags.map((tag) {
      final transactions = byTag[tag.id] ?? const <db.Transaction>[];
      var totalExpenses = 0.0;
      var totalIncome = 0.0;
      DateTime? lastTransactionDate;
      final expensesByCategory = <String, double>{};

      for (final transaction in transactions) {
        if (transaction.isExpense) {
          totalExpenses += transaction.amount;
          final categoryId = transaction.categoryId;
          if (categoryId != null && categoryId.isNotEmpty) {
            expensesByCategory[categoryId] =
                (expensesByCategory[categoryId] ?? 0) + transaction.amount;
          }
        } else {
          totalIncome += transaction.amount;
        }
        if (lastTransactionDate == null ||
            transaction.date.isAfter(lastTransactionDate)) {
          lastTransactionDate = transaction.date;
        }
      }

      String? topCategoryName;
      if (expensesByCategory.isNotEmpty) {
        final topCategoryId = expensesByCategory.entries
            .reduce((a, b) => a.value >= b.value ? a : b)
            .key;
        topCategoryName = categoryNames[topCategoryId];
      }

      return TagSummary(
        tag: tag,
        totalExpenses: totalExpenses,
        totalIncome: totalIncome,
        balance: totalIncome - totalExpenses,
        transactionCount: transactions.length,
        topCategoryName: topCategoryName,
        lastTransactionDate: lastTransactionDate,
      );
    }).toList();
  }
}
