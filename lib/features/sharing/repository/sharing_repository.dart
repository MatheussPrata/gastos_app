import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kuanto_app/core/api/dio_client.dart';
import 'package:kuanto_app/core/api/endpoints.dart';
import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/storage/secure_storage_config.dart';
import 'package:kuanto_app/features/planning/models/planning_models.dart';
import 'package:kuanto_app/features/planning/repository/planning_repository.dart';
import 'package:kuanto_app/features/sharing/models/sharing_models.dart';
import 'package:kuanto_app/features/transactions/repository/transactions_repository.dart';

final sharingRepositoryProvider = Provider<SharingRepository>((ref) {
  return SharingRepository();
});

/// Cliente do compartilhamento entre duas contas/dispositivos.
class SharingRepository {
  SharingRepository({
    DioClient? dioClient,
    db.AppDatabase? database,
    FlutterSecureStorage? storage,
  })  : _dioClient = dioClient ?? DioClient(),
        _db = database ?? db.AppDatabase(),
        _storage = storage ?? SecureStorageConfig.create();

  static const String _cacheKey = 'sharing_connection';

  final DioClient _dioClient;
  final db.AppDatabase _db;
  final FlutterSecureStorage _storage;

  /// Busca a conexao no servidor. Se estiver offline, usa o cache local.
  Future<SharingConnection?> getConnection() async {
    if (await _isGuestMode()) return null;

    try {
      final response = await _dioClient.dio.get(ApiEndpoints.connections);
      final data = response.data is Map ? response.data['data'] : null;
      final connectionJson = data is Map ? data['connection'] : null;

      final prefs = await SharedPreferences.getInstance();
      if (connectionJson is Map<String, dynamic>) {
        final connection = SharingConnection.fromJson(connectionJson);
        await prefs.setString(_cacheKey, jsonEncode(connection.toJson()));
        return connection;
      }

      await prefs.remove(_cacheKey);
      return null;
    } on DioException catch (e) {
      final cached = await getCachedConnection();
      if (cached != null) return cached;
      throw SharingException(_messageFor(e));
    }
  }

  Future<SharingConnection?> getCachedConnection() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return SharingConnection.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<SharingInvite> createInvite() async {
    try {
      final response = await _dioClient.dio.post(
        '${ApiEndpoints.connections}/invite',
      );
      final data = response.data is Map ? response.data['data'] : null;
      if (data is! Map<String, dynamic>) {
        throw const SharingException('Resposta invalida do servidor');
      }
      return SharingInvite.fromJson(data);
    } on DioException catch (e) {
      throw SharingException(_messageFor(e));
    }
  }

  Future<SharingConnection> join(String code) async {
    try {
      final response = await _dioClient.dio.post(
        '${ApiEndpoints.connections}/join',
        data: {'inviteCode': code.trim().toUpperCase()},
      );
      final data = response.data is Map ? response.data['data'] : null;
      final connectionJson = data is Map ? data['connection'] : null;
      if (connectionJson is! Map<String, dynamic>) {
        throw const SharingException('Resposta invalida do servidor');
      }
      final connection = SharingConnection.fromJson(connectionJson);
      await _cacheConnection(connection);
      return connection;
    } on DioException catch (e) {
      throw SharingException(_messageFor(e));
    }
  }

  Future<SharingConnection> updateSharing(
    SharingConnection connection, {
    bool? shareTransactions,
    bool? shareIncomes,
    bool? shareCards,
  }) async {
    try {
      final response = await _dioClient.dio.patch(
        '${ApiEndpoints.connections}/${connection.id}',
        data: {
          if (shareTransactions != null) 'shareTransactions': shareTransactions,
          if (shareIncomes != null) 'shareIncomes': shareIncomes,
          if (shareCards != null) 'shareCards': shareCards,
        },
      );
      final data = response.data is Map ? response.data['data'] : null;
      final connectionJson = data is Map ? data['connection'] : null;
      if (connectionJson is! Map<String, dynamic>) {
        throw const SharingException('Resposta invalida do servidor');
      }
      final updated = SharingConnection.fromJson(connectionJson);
      await _cacheConnection(updated);
      return updated;
    } on DioException catch (e) {
      throw SharingException(_messageFor(e));
    }
  }

  Future<void> disconnect(SharingConnection connection) async {
    try {
      await _dioClient.dio.delete(
        '${ApiEndpoints.connections}/${connection.id}',
      );
      await _cleanupPartnerData(connection);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cacheKey);
    } on DioException catch (e) {
      throw SharingException(_messageFor(e));
    }
  }

  /// Envia os dados locais e baixa o que o parceiro compartilha.
  Future<SharingSyncResult> syncNow({DateTime? planMonth}) async {
    if (await _isGuestMode()) {
      return const SharingSyncResult();
    }

    // Envia transacoes pendentes mesmo quando ainda nao existe parceiro.
    await TransactionsRepository().syncPendingTransactions();

    final connection = await getConnection();
    if (connection == null) {
      return const SharingSyncResult();
    }

    final result = await _pullPartnerData(connection, planMonth: planMonth);
    if (result.hasPartner) {
      await _cacheConnection(
        connection.copyWith(lastSyncedAt: DateTime.now()),
      );
    }
    return result;
  }

  Future<SharingSyncResult> _pullPartnerData(
    SharingConnection connection, {
    DateTime? planMonth,
  }) async {
    try {
      final monthQuery = planMonth == null
          ? ''
          : '?month=${planMonth.year}-'
              '${planMonth.month.toString().padLeft(2, '0')}';
      final response =
          await _dioClient.dio.get('${ApiEndpoints.syncPartner}$monthQuery');
      final data = response.data is Map ? response.data['data'] : null;
      if (data is! Map<String, dynamic>) {
        return SharingSyncResult(partnerUsername: connection.partnerUsername);
      }

      final sharing =
          data['sharing'] is Map ? data['sharing'] as Map : const {};
      final shareTransactions = sharing['transactions'] as bool? ?? true;
      final shareIncomes = sharing['incomes'] as bool? ?? true;
      final shareCards = sharing['cards'] as bool? ?? true;

      if (!shareTransactions && !shareIncomes) {
        await _removePartnerTransactions(connection.partnerUserId);
      } else {
        if (!shareTransactions) {
          await _removePartnerTransactionsByType(
            connection.partnerUserId,
            isExpense: true,
          );
        }
        if (!shareIncomes) {
          await _removePartnerTransactionsByType(
            connection.partnerUserId,
            isExpense: false,
          );
        }
      }
      if (!shareCards) {
        await _removePartnerCards(connection.partnerUserId);
        await _removePartnerCardTransactions(connection.partnerUserId);
      }

      final transactions = data['transactions'] as List? ?? const [];
      final creditCards = data['creditCards'] as List? ?? const [];
      final receipts = data['receipts'] as List? ?? const [];

      var pulledTransactions = 0;
      for (final item in transactions) {
        if (item is! Map) continue;
        await _mergePartnerTransaction(
          Map<String, dynamic>.from(item),
          connection.partnerUserId,
        );
        pulledTransactions++;
      }

      var pulledCards = 0;
      if (shareCards) {
        for (final item in creditCards) {
          if (item is! Map) continue;
          await _mergePartnerCreditCard(
            Map<String, dynamic>.from(item),
            connection.partnerUserId,
          );
          pulledCards++;
        }
      }

      for (final item in receipts) {
        if (item is! Map) continue;
        await _mergePartnerReceipt(Map<String, dynamic>.from(item));
      }

      final budgetPlanJson = data['budgetPlan'];
      if (budgetPlanJson is Map) {
        try {
          final remote = BudgetPlan.fromJson(
            Map<String, dynamic>.from(budgetPlanJson),
          );
          await PlanningRepository(database: _db).mergeRemotePlan(remote);
        } catch (_) {
          // Plano remoto invalido nao impede o resto da sincronizacao.
        }
      }

      return SharingSyncResult(
        partnerUsername: connection.partnerUsername,
        pulledTransactions: pulledTransactions,
        pulledCards: pulledCards,
        shareTransactions: shareTransactions,
        shareIncomes: shareIncomes,
        shareCards: shareCards,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        // O parceiro desconectou. Limpa o cache para a tela refletir.
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_cacheKey);
        await _cleanupPartnerData(connection);
        return const SharingSyncResult();
      }
      throw SharingException(_messageFor(e));
    }
  }

  Future<void> _mergePartnerTransaction(
    Map<String, dynamic> json,
    String partnerUserId,
  ) async {
    final id = json['id'] as String?;
    if (id == null) return;

    final date = DateTime.tryParse(json['date']?.toString() ?? '');
    if (date == null) return;

    final createdAt = DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
        DateTime.now();
    final updatedAt =
        DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? createdAt;

    await _db.into(_db.transactions).insertOnConflictUpdate(
          db.TransactionsCompanion(
            id: Value(id),
            userId: Value(json['userId'] as String? ?? partnerUserId),
            amount: Value(_toDouble(json['amount'])),
            description: Value(json['description'] as String? ?? ''),
            date: Value(date),
            categoryId: Value(json['categoryId'] as String?),
            subcategoryId: Value(json['subcategoryId'] as String?),
            creditCardId: Value(json['creditCardId'] as String?),
            paymentMethod: Value(json['paymentMethod'] as String? ?? ''),
            isExpense: Value(json['isExpense'] as bool? ?? true),
            isInstallment: Value(json['isInstallment'] as bool? ?? false),
            installmentNumber: Value(json['installmentNumber'] as int? ?? 1),
            totalInstallments: Value(json['totalInstallments'] as int? ?? 1),
            installmentGroupId: Value(json['installmentGroupId'] as String?),
            notes: Value(json['notes'] as String?),
            ownerId: Value(json['ownerId'] as String? ?? partnerUserId),
            receiptId: Value(json['receiptId']?.toString()),
            partnerSynced: const Value(true),
            createdAt: Value(createdAt),
            updatedAt: Value(updatedAt),
            isSynced: const Value(true),
          ),
        );
  }

  Future<void> _mergePartnerReceipt(Map<String, dynamic> json) async {
    final id = json['id']?.toString();
    if (id == null || id.isEmpty) return;

    final issueDate =
        DateTime.tryParse(json['issueDate']?.toString() ?? '') ??
            DateTime.now();
    final createdAt =
        DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? issueDate;
    final updatedAt =
        DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? createdAt;
    final transactionId = json['transactionId']?.toString() ?? '';
    final totalAmount = _toDouble(json['totalAmount']);
    final discountAmount = _toDouble(json['discountAmount']);
    final rawItems = json['items'];

    var itemsGrossSum = 0.0;
    if (rawItems is List) {
      for (final itemRaw in rawItems) {
        if (itemRaw is! Map) continue;
        final gross = _toDouble(itemRaw['grossTotal']);
        if (gross > 0) {
          itemsGrossSum += gross;
        } else {
          itemsGrossSum +=
              _toDouble(itemRaw['totalPrice']) + _toDouble(itemRaw['discount']);
        }
      }
    }
    final rawSubtotal = _toDouble(json['subtotalAmount']);
    final subtotalAmount = rawSubtotal > 0
        ? rawSubtotal
        : (itemsGrossSum > 0 ? itemsGrossSum : totalAmount + discountAmount);
    final rawTotalDiscount = _toDouble(json['totalDiscount']);
    final totalDiscount = rawTotalDiscount > 0
        ? rawTotalDiscount
        : (subtotalAmount > totalAmount
            ? subtotalAmount - totalAmount
            : discountAmount);

    await _db.transaction(() async {
      await _db.into(_db.receipts).insertOnConflictUpdate(
            db.ReceiptsCompanion(
              id: Value(id),
              transactionId: Value(transactionId),
              establishmentName:
                  Value(json['establishmentName']?.toString() ?? ''),
              establishmentCnpj:
                  Value(json['establishmentCnpj']?.toString() ?? ''),
              issueDate: Value(issueDate),
              totalAmount: Value(totalAmount),
              subtotalAmount: Value(subtotalAmount),
              totalDiscount: Value(totalDiscount < 0 ? 0.0 : totalDiscount),
              discountAmount: Value(discountAmount),
              paymentMethod: Value(json['paymentMethod']?.toString() ?? ''),
              accessKey: Value(json['accessKey']?.toString()),
              rawUrl: Value(json['rawUrl']?.toString()),
              createdAt: Value(createdAt),
              updatedAt: Value(updatedAt),
              isSynced: const Value(true),
            ),
          );

      await (_db.delete(_db.receiptItems)
            ..where((i) => i.receiptId.equals(id)))
          .go();

      if (rawItems is List) {
        for (var idx = 0; idx < rawItems.length; idx++) {
          final itemRaw = rawItems[idx];
          if (itemRaw is! Map) continue;
          final item = Map<String, dynamic>.from(itemRaw);
          final itemId = item['id']?.toString();
          if (itemId == null || itemId.isEmpty) continue;
          final itemNet = _toDouble(item['totalPrice']);
          final itemDiscount = _toDouble(item['discount']);
          final rawItemGross = _toDouble(item['grossTotal']);
          final itemGross =
              rawItemGross > 0 ? rawItemGross : itemNet + itemDiscount;
          final itemCreatedAt =
              DateTime.tryParse(item['createdAt']?.toString() ?? '') ??
                  createdAt;
          final itemUpdatedAt =
              DateTime.tryParse(item['updatedAt']?.toString() ?? '') ??
                  updatedAt;
          await _db.into(_db.receiptItems).insert(
                db.ReceiptItemsCompanion(
                  id: Value(itemId),
                  receiptId: Value(id),
                  name: Value(item['name']?.toString() ?? ''),
                  code: Value(item['code']?.toString()),
                  quantity: Value(
                    item['quantity'] == null
                        ? 1.0
                        : _toDouble(item['quantity']),
                  ),
                  unit: Value(item['unit']?.toString() ?? 'UN'),
                  unitPrice: Value(_toDouble(item['unitPrice'])),
                  grossTotal: Value(itemGross),
                  totalPrice: Value(itemNet),
                  discount: Value(itemDiscount),
                  category: Value(item['category']?.toString() ?? 'Outros'),
                  sortOrder: Value(
                    (item['sortOrder'] is num)
                        ? (item['sortOrder'] as num).toInt()
                        : idx,
                  ),
                  createdAt: Value(itemCreatedAt),
                  updatedAt: Value(itemUpdatedAt),
                  isSynced: const Value(true),
                ),
              );
        }
      }
    });
  }

  Future<void> _mergePartnerCreditCard(
    Map<String, dynamic> json,
    String partnerUserId,
  ) async {
    final id = json['id']?.toString();
    if (id == null || id.isEmpty) return;

    await _db.into(_db.creditCards).insertOnConflictUpdate(
          db.CreditCardsCompanion(
            id: Value(id),
            name: Value(json['name']?.toString() ?? 'Cartão do parceiro'),
            color: Value(
              (json['color'] is num) ? (json['color'] as num).toInt() : 0,
            ),
            lastFourDigits: Value(json['lastFourDigits']?.toString() ?? ''),
            brand: Value(json['brand']?.toString() ?? ''),
            limitAmount: Value(_toDouble(json['limitAmount'])),
            closingDay: Value(
              (json['closingDay'] is num)
                  ? (json['closingDay'] as num).toInt()
                  : 1,
            ),
            dueDay: Value(
              (json['dueDay'] is num) ? (json['dueDay'] as num).toInt() : 1,
            ),
            isActive: Value(json['isActive'] as bool? ?? true),
            sortOrder: Value(
              (json['sortOrder'] is num)
                  ? (json['sortOrder'] as num).toInt()
                  : 0,
            ),
            ownerId: Value(json['ownerId']?.toString() ?? partnerUserId),
            partnerSynced: const Value(true),
            isSynced: const Value(true),
          ),
        );
  }

  Future<void> _cacheConnection(SharingConnection connection) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cacheKey, jsonEncode(connection.toJson()));
  }

  Future<void> _cleanupPartnerData(SharingConnection connection) async {
    try {
      await _removePartnerTransactions(connection.partnerUserId);
      await _removePartnerCards(connection.partnerUserId);
    } catch (_) {}
  }

  Future<void> _removePartnerTransactions(String partnerUserId) async {
    await (_db.delete(_db.transactions)
          ..where((t) => t.userId.equals(partnerUserId)))
        .go();
  }

  Future<void> _removePartnerTransactionsByType(
    String partnerUserId, {
    required bool isExpense,
  }) async {
    await (_db.delete(_db.transactions)
          ..where((t) =>
              t.userId.equals(partnerUserId) & t.isExpense.equals(isExpense)))
        .go();
  }

  Future<void> _removePartnerCardTransactions(String partnerUserId) async {
    await (_db.delete(_db.transactions)
          ..where((t) =>
              t.userId.equals(partnerUserId) & t.creditCardId.isNotNull()))
        .go();
  }

  Future<void> _removePartnerCards(String partnerUserId) async {
    await (_db.delete(_db.creditCards)
          ..where((c) => c.ownerId.equals(partnerUserId)))
        .go();
  }

  Future<bool> _isGuestMode() async {
    try {
      final value = await _storage.read(key: StorageKeys.isGuestMode);
      return value == 'true';
    } catch (_) {
      return false;
    }
  }

  String _messageFor(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) {
      return data['message'].toString();
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Tempo de conexao esgotado. Tente novamente.';
      case DioExceptionType.connectionError:
        return 'Sem conexao com o servidor.';
      default:
        return e.message ?? 'Erro inesperado';
    }
  }
}

class SharingException implements Exception {
  const SharingException(this.message);
  final String message;
  @override
  String toString() => message;
}

double _toDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}
