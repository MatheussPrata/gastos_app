import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'dart:io';

part 'app_database.g.dart';

/// Users table - local cache of authenticated user
class Users extends Table {
  TextColumn get id => text()();
  TextColumn get email => text()();
  TextColumn get username => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  BoolColumn get isAdmin => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Categories table
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get color => integer()();
  TextColumn get icon => text()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  BoolColumn get isExpenseDefault =>
      boolean().withDefault(const Constant(true))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Subcategories table
class Subcategories extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId => text()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Credit cards table
class CreditCards extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get color => integer()();
  TextColumn get lastFourDigits => text().withDefault(const Constant(''))();
  TextColumn get brand => text().withDefault(const Constant(''))();
  RealColumn get limitAmount => real().withDefault(const Constant(0.0))();
  IntColumn get closingDay => integer().withDefault(const Constant(1))();
  IntColumn get dueDay => integer().withDefault(const Constant(1))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  TextColumn get ownerId => text().nullable()();
  BoolColumn get partnerSynced =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Transactions table
class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  RealColumn get amount => real()();
  TextColumn get description => text()();
  DateTimeColumn get date => dateTime()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get subcategoryId => text().nullable()();
  TextColumn get creditCardId => text().nullable()();
  TextColumn get paymentMethod => text().withDefault(const Constant(''))();
  BoolColumn get isExpense => boolean().withDefault(const Constant(true))();
  BoolColumn get isInstallment =>
      boolean().withDefault(const Constant(false))();
  IntColumn get installmentNumber => integer().withDefault(const Constant(1))();
  IntColumn get totalInstallments => integer().withDefault(const Constant(1))();
  TextColumn get installmentGroupId => text().nullable()();
  BoolColumn get isPaid => boolean().withDefault(const Constant(true))();
  TextColumn get notes => text().nullable()();
  TextColumn get ownerId => text().nullable()();
  BoolColumn get partnerSynced =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  /// Quando verdadeiro, o aparelho avisa antes e no dia do vencimento.
  /// A antecedencia vem das configuracoes de notificacoes.
  BoolColumn get reminderEnabled =>
      boolean().withDefault(const Constant(false))();

  /// ID do cupom fiscal vinculado (NFC-e), se houver.
  TextColumn get receiptId => text().nullable()();

  /// Tag / centro de custo / viagem associado, se houver.
  TextColumn get tagId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Tags, centros de custo e viagens.
@DataClassName('Tag')
class Tags extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  IntColumn get color => integer().withDefault(const Constant(0xFF2D9CDB))();
  TextColumn get icon => text().withDefault(const Constant('sell'))();

  /// 'tag' | 'cost_center' | 'trip'
  TextColumn get kind => text().withDefault(const Constant('tag'))();
  DateTimeColumn get startDate => dateTime().nullable()();
  DateTimeColumn get endDate => dateTime().nullable()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Recurring transactions table
class RecurringTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get description => text()();
  RealColumn get amount => real()();
  TextColumn get type => text()(); // 'income' or 'expense'
  TextColumn get categoryId => text().nullable()();
  TextColumn get subcategoryId => text().nullable()();
  TextColumn get creditCardId => text().nullable()();
  TextColumn get frequency =>
      text()(); // 'daily', 'weekly', 'monthly', 'yearly'
  IntColumn get dayOfMonth => integer()();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get nextDueDate => dateTime()();
  DateTimeColumn get lastGeneratedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// App settings table
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {key};
}

/// Budget plans table (monthly financial planning)
class BudgetPlans extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();

  /// Reference month, normalized to the first day (local time).
  DateTimeColumn get month => dateTime()();

  /// 'individual' or 'couple' (see BudgetScope in planning_models.dart).
  TextColumn get scope => text().withDefault(const Constant('individual'))();

  /// 'manual' or 'actual' (see IncomeMode in planning_models.dart).
  TextColumn get incomeMode => text().withDefault(const Constant('manual'))();
  RealColumn get manualIncome => real().withDefault(const Constant(0.0))();
  RealColumn get monthlyBudget => real().withDefault(const Constant(0.0))();

  /// Serialized List<CategoryBudget>.
  TextColumn get categoriesJson => text().withDefault(const Constant('[]'))();

  /// Serialized NotificationSettings.
  TextColumn get notificationsJson =>
      text().withDefault(const Constant('{}'))();

  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Budget alerts table (thresholds reached per category/month plan)
class BudgetAlerts extends Table {
  TextColumn get id => text()();
  TextColumn get planId => text()();
  TextColumn get categoryId => text()();
  TextColumn get categoryName => text()();
  TextColumn get scope => text().withDefault(const Constant('individual'))();
  IntColumn get threshold => integer()();
  RealColumn get spentAmount => real()();
  RealColumn get allocatedAmount => real()();
  DateTimeColumn get triggeredAt => dateTime()();
  BoolColumn get read => boolean().withDefault(const Constant(false))();
  BoolColumn get dismissed => boolean().withDefault(const Constant(false))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Tombstones for records deleted while offline.
///
/// A row here means "delete this id on the server on the next sync".
/// Without it, a restore would resurrect everything the user deleted.
class PendingDeletions extends Table {
  TextColumn get id => text()();
  TextColumn get entityType => text()();
  TextColumn get remoteId => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Connections table (for sharing with partner)
class Connections extends Table {
  TextColumn get id => text()();
  TextColumn get myUserId => text()();
  TextColumn get partnerUserId => text()();
  TextColumn get partnerUsername => text()();
  TextColumn get inviteCode => text()();
  DateTimeColumn get createdAt => dateTime()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Fiscal receipts table (NFC-e / Cupom Fiscal)
class Receipts extends Table {
  TextColumn get id => text()();
  TextColumn get transactionId => text()();
  TextColumn get establishmentName => text()();
  TextColumn get establishmentCnpj => text().withDefault(const Constant(''))();
  DateTimeColumn get issueDate => dateTime()();
  RealColumn get totalAmount => real()();
  RealColumn get subtotalAmount => real().withDefault(const Constant(0.0))();
  RealColumn get totalDiscount => real().withDefault(const Constant(0.0))();
  RealColumn get discountAmount => real().withDefault(const Constant(0.0))();
  TextColumn get paymentMethod => text().withDefault(const Constant(''))();
  TextColumn get accessKey => text().nullable()();
  TextColumn get rawUrl => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Items within a fiscal receipt
class ReceiptItems extends Table {
  TextColumn get id => text()();
  TextColumn get receiptId => text()();
  TextColumn get name => text()();
  TextColumn get code => text().nullable()();
  RealColumn get quantity => real().withDefault(const Constant(1.0))();
  TextColumn get unit => text().withDefault(const Constant('UN'))();
  RealColumn get unitPrice => real().withDefault(const Constant(0.0))();
  RealColumn get grossTotal => real().withDefault(const Constant(0.0))();
  RealColumn get totalPrice => real().withDefault(const Constant(0.0))();
  RealColumn get discount => real().withDefault(const Constant(0.0))();
  TextColumn get category => text().withDefault(const Constant('Outros'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Transações capturadas automaticamente por notificações bancárias.
/// Ficam pendentes de revisão/confirmacao pelo usuario.
@DataClassName('PendingCapturedTransaction')
class PendingCapturedTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get source => text().withDefault(const Constant('notification'))();
  TextColumn get packageName => text()();
  TextColumn get bankName => text()();
  RealColumn get amount => real()();
  TextColumn get description => text()();
  BoolColumn get isExpense => boolean().withDefault(const Constant(true))();
  TextColumn get paymentMethod => text().nullable()();
  DateTimeColumn get capturedAt => dateTime()();
  DateTimeColumn get transactionDate => dateTime()();
  TextColumn get rawTitle => text()();
  TextColumn get rawText => text()();
  TextColumn get fingerprint => text()();
  TextColumn get status => text().withDefault(const Constant('pending'))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Metas financeiras (ex.: juntar para uma viagem).
@DataClassName('Goal')
class Goals extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  RealColumn get targetAmount => real()();
  RealColumn get savedAmount => real().withDefault(const Constant(0.0))();
  DateTimeColumn get targetDate => dateTime().nullable()();
  IntColumn get color => integer().withDefault(const Constant(0xFF2EC4B6))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [
  Users,
  Categories,
  Subcategories,
  CreditCards,
  Transactions,
  RecurringTransactions,
  AppSettings,
  BudgetPlans,
  BudgetAlerts,
  Connections,
  PendingDeletions,
  Receipts,
  ReceiptItems,
  Goals,
  PendingCapturedTransactions,
  Tags,
])
class AppDatabase extends _$AppDatabase {
  factory AppDatabase() => _instance;

  static final AppDatabase _instance = AppDatabase._();

  AppDatabase._() : super(_openConnection());

  /// Base em memoria (ou executor alternativo) para testes.
  AppDatabase.forTesting(QueryExecutor executor) : super(executor);

  @override
  int get schemaVersion => 18;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createIndexes();
        },
        onUpgrade: (m, from, to) async {
          if (from < 15) {
            await m.createTable(pendingCapturedTransactions);
          }
          if (from < 14) {
            await m.addColumn(transactions, transactions.isPaid);
          }
          if (from < 2) {
            await m.addColumn(transactions, transactions.paymentMethod);
          }
          if (from < 3) {
            // Non-destructive: drift's createTable emits CREATE TABLE IF NOT
            // EXISTS, so existing tables and data are preserved.
            await m.createTable(budgetPlans);
            await m.createTable(budgetAlerts);
          }
          if (from < 4) {
            // Existing plans/alerts become individual by default.
            await m.addColumn(budgetPlans, budgetPlans.scope);
            await m.addColumn(budgetAlerts, budgetAlerts.scope);
          }
          if (from < 5) {
            await m.createTable(pendingDeletions);
          }
          if (from < 6) {
            // A v6 adicionava reminder_at; a v6 nunca chegou a um aparelho real,
            // por isso a coluna e criada aqui como texto solto para a migracao
            // seguinte poder converte-la.
            await customStatement(
              'ALTER TABLE transactions ADD COLUMN reminder_at INTEGER',
            );
          }
          if (from < 7) {
            await m.addColumn(transactions, transactions.reminderEnabled);
            if (from >= 6) {
              // A versao 6 guardava uma data/hora exata por transacao. Passa a
              // ser um simples "avisar" e a antecedencia vem das configuracoes.
              // Quem tinha lembrete continua com lembrete ligado.
              await customStatement(
                'UPDATE transactions SET reminder_enabled = 1 '
                'WHERE reminder_at IS NOT NULL',
              );
              try {
                await customStatement(
                  'ALTER TABLE transactions DROP COLUMN reminder_at',
                );
              } catch (_) {
                // SQLite antigo: a coluna fica, mas deixa de ser usada.
              }
            }
          }
          if (from < 8) {
            await m.createTable(receipts);
            await m.createTable(receiptItems);
            await m.addColumn(transactions, transactions.receiptId);
          }
          if (from < 9) {
            await m.createTable(goals);
          }
          if (from < 10) {
            await m.addColumn(receipts, receipts.discountAmount);
            await m.addColumn(receiptItems, receiptItems.discount);
          }
          if (from < 11) {
            await m.addColumn(receipts, receipts.isSynced);
            await customStatement(
              'UPDATE transactions SET receipt_id = ('
              'SELECT r.id FROM receipts r WHERE r.transaction_id = transactions.id LIMIT 1'
              ') WHERE (receipt_id IS NULL OR receipt_id = \'\') AND EXISTS ('
              'SELECT 1 FROM receipts r WHERE r.transaction_id = transactions.id'
              ')',
            );
          }
          if (from < 12) {
            await m.addColumn(receipts, receipts.subtotalAmount);
            await m.addColumn(receipts, receipts.totalDiscount);
            await m.addColumn(receipts, receipts.updatedAt);
            await m.addColumn(receiptItems, receiptItems.grossTotal);
            await m.addColumn(receiptItems, receiptItems.createdAt);
            await m.addColumn(receiptItems, receiptItems.updatedAt);
            await m.addColumn(receiptItems, receiptItems.isSynced);

            await customStatement(
              'UPDATE receipt_items '
              'SET gross_total = total_price + discount '
              'WHERE gross_total <= 0',
            );
            await customStatement(
              'UPDATE receipt_items '
              'SET created_at = COALESCE(created_at, (SELECT r.created_at FROM receipts r WHERE r.id = receipt_items.receipt_id)), '
              'updated_at = COALESCE(updated_at, (SELECT r.created_at FROM receipts r WHERE r.id = receipt_items.receipt_id))',
            );
            await customStatement(
              'UPDATE receipts '
              'SET subtotal_amount = COALESCE(('
              'SELECT SUM(ri.gross_total) FROM receipt_items ri WHERE ri.receipt_id = receipts.id'
              '), total_amount + discount_amount), '
              'updated_at = COALESCE(updated_at, created_at) '
              'WHERE subtotal_amount <= 0',
            );
            await customStatement(
              'UPDATE receipts '
              'SET total_discount = CASE '
              'WHEN subtotal_amount > total_amount THEN (subtotal_amount - total_amount) '
              'ELSE discount_amount END '
              'WHERE total_discount <= 0',
            );
          }
          if (from < 13) {
            await m.addColumn(goals, goals.updatedAt);
            await customStatement(
              'UPDATE goals SET updated_at = COALESCE(updated_at, created_at)',
            );
            await customStatement('DROP TABLE IF EXISTS shopping_items');
            await customStatement('DROP TABLE IF EXISTS sessions');
            await customStatement('DROP TABLE IF EXISTS password_reset_tokens');
          }
          if (from < 16) {
            await m.createTable(tags);
            await m.addColumn(transactions, transactions.tagId);
          }
          if (from < 17) {
            await _createIndexes();
          }
          if (from < 18) {
            await m.addColumn(creditCards, creditCards.ownerId);
            await m.addColumn(creditCards, creditCards.partnerSynced);
          }
        },
      );

  Future<void> _createIndexes() async {
    const statements = [
      'CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions (date)',
      'CREATE INDEX IF NOT EXISTS idx_transactions_category_id ON transactions (category_id)',
      'CREATE INDEX IF NOT EXISTS idx_transactions_credit_card_id ON transactions (credit_card_id)',
      'CREATE INDEX IF NOT EXISTS idx_transactions_tag_id ON transactions (tag_id)',
      'CREATE INDEX IF NOT EXISTS idx_transactions_is_synced ON transactions (is_synced)',
      'CREATE INDEX IF NOT EXISTS idx_transactions_installment_group_id ON transactions (installment_group_id)',
      'CREATE INDEX IF NOT EXISTS idx_recurring_transactions_is_active ON recurring_transactions (is_active)',
      'CREATE INDEX IF NOT EXISTS idx_recurring_transactions_next_due_date ON recurring_transactions (next_due_date)',
      'CREATE INDEX IF NOT EXISTS idx_receipt_items_receipt_id ON receipt_items (receipt_id)',
      'CREATE INDEX IF NOT EXISTS idx_pending_deletions_entity_type ON pending_deletions (entity_type)',
    ];
    for (final stmt in statements) {
      await customStatement(stmt);
    }
  }

  // Clear all data (for logout)
  Future<void> clearAllData() {
    return transaction(() async {
      await delete(receiptItems).go();
      await delete(receipts).go();
      await delete(pendingCapturedTransactions).go();
      await delete(goals).go();
      await delete(tags).go();
      await delete(budgetAlerts).go();
      await delete(budgetPlans).go();
      await delete(transactions).go();
      await delete(recurringTransactions).go();
      await delete(categories).go();
      await delete(subcategories).go();
      await delete(creditCards).go();
      await delete(appSettings).go();
      await delete(connections).go();
      await delete(pendingDeletions).go();
      await delete(users).go();
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'gastos.db'));

    // Banco cifrado de versao antiga: preserva e recomeca (o sync repoe).
    if (await file.exists() && !await _isPlaintextDatabase(file)) {
      final stamp = DateTime.now().millisecondsSinceEpoch;
      try {
        await file.rename('${file.path}.encrypted-$stamp.bak');
      } catch (error) {
        debugPrint('Falha ao mover banco cifrado: $error');
      }
    }

    return NativeDatabase.createInBackground(file);
  });
}

/// Um banco SQLite em texto puro comeca com o header oficial.
Future<bool> _isPlaintextDatabase(File file) async {
  if (!await file.exists()) return false;
  final raf = await file.open();
  try {
    final header = await raf.read(16);
    return header.length == 16 &&
        String.fromCharCodes(header) == 'SQLite format 3\u0000';
  } catch (_) {
    return false;
  } finally {
    await raf.close();
  }
}
