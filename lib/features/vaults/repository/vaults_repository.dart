import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kuanto_app/core/api/dio_client.dart';
import 'package:kuanto_app/core/api/endpoints.dart';
import 'package:kuanto_app/core/storage/secure_storage_config.dart';
import 'package:kuanto_app/features/vaults/models/vault_models.dart';

final vaultsRepositoryProvider = Provider<VaultsRepository>((ref) {
  return VaultsRepository();
});

class VaultsRepository {
  VaultsRepository({
    DioClient? dioClient,
    FlutterSecureStorage? storage,
  })  : _dioClient = dioClient ?? DioClient(),
        _storage = storage ?? SecureStorageConfig.create();

  static const String _cacheListKey = 'kuanto_vaults_cache_v1';

  final DioClient _dioClient;
  final FlutterSecureStorage _storage;

  Future<bool> _isGuestMode() async {
    try {
      return await _storage.read(key: StorageKeys.isGuestMode) == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<List<Vault>> listVaults({bool includeArchived = false}) async {
    if (await _isGuestMode()) return const [];

    try {
      final response = await _dioClient.dio.get(
        ApiEndpoints.vaults,
        queryParameters: {
          if (includeArchived) 'includeArchived': 'true',
        },
      );
      final data = response.data is Map ? response.data['data'] : null;
      final raw = data is Map ? data['vaults'] as List? : null;
      final vaults = [
        for (final item in raw ?? const [])
          if (item is Map) Vault.fromJson(Map<String, dynamic>.from(item)),
      ];
      if (!includeArchived) {
        await _saveCache(vaults);
      }
      return vaults;
    } on DioException catch (e) {
      final cached = await _readCache();
      if (cached != null) return cached;
      throw VaultsException(_messageFor(e));
    }
  }

  Future<Vault> getVaultDetail(String vaultId) async {
    try {
      final response =
          await _dioClient.dio.get('${ApiEndpoints.vaults}/$vaultId');
      final data = response.data is Map ? response.data['data'] : null;
      final raw = data is Map ? data['vault'] : null;
      if (raw is! Map) {
        throw const VaultsException('Cofre não encontrado');
      }
      return Vault.fromJson(Map<String, dynamic>.from(raw));
    } on DioException catch (e) {
      throw VaultsException(_messageFor(e));
    }
  }

  Future<Vault> createVault({
    required String name,
    String? description,
    VaultPeriodType periodType = VaultPeriodType.flexible,
    double? targetAmount,
    double? monthlyTarget,
    DateTime? targetDate,
    int color = 0xFF2D9CDB,
    String icon = 'savings',
    bool isShared = true,
  }) async {
    try {
      final response = await _dioClient.dio.post(
        ApiEndpoints.vaults,
        data: {
          'name': name.trim(),
          if (description != null && description.trim().isNotEmpty)
            'description': description.trim(),
          'periodType': periodType.apiValue,
          if (targetAmount != null) 'targetAmount': targetAmount,
          if (monthlyTarget != null) 'monthlyTarget': monthlyTarget,
          if (targetDate != null)
            'targetDate': targetDate.toUtc().toIso8601String(),
          'color': color,
          'icon': icon,
          'isShared': isShared,
        },
      );
      final data = response.data is Map ? response.data['data'] : null;
      final raw = data is Map ? data['vault'] : null;
      if (raw is! Map) {
        throw const VaultsException('Resposta inválida do servidor');
      }
      return Vault.fromJson(Map<String, dynamic>.from(raw));
    } on DioException catch (e) {
      throw VaultsException(_messageFor(e));
    }
  }

  Future<Vault> updateVault(
    String vaultId, {
    String? name,
    String? description,
    VaultPeriodType? periodType,
    double? targetAmount,
    bool clearTargetAmount = false,
    double? monthlyTarget,
    bool clearMonthlyTarget = false,
    DateTime? targetDate,
    bool clearTargetDate = false,
    int? color,
    String? icon,
    bool? isArchived,
  }) async {
    try {
      final payload = <String, dynamic>{
        if (name != null) 'name': name.trim(),
        if (description != null) 'description': description.trim(),
        if (periodType != null) 'periodType': periodType.apiValue,
        if (clearTargetAmount)
          'targetAmount': null
        else if (targetAmount != null)
          'targetAmount': targetAmount,
        if (clearMonthlyTarget)
          'monthlyTarget': null
        else if (monthlyTarget != null)
          'monthlyTarget': monthlyTarget,
        if (clearTargetDate)
          'targetDate': null
        else if (targetDate != null)
          'targetDate': targetDate.toUtc().toIso8601String(),
        if (color != null) 'color': color,
        if (icon != null) 'icon': icon,
        if (isArchived != null) 'isArchived': isArchived,
      };

      final response = await _dioClient.dio.patch(
        '${ApiEndpoints.vaults}/$vaultId',
        data: payload,
      );
      final data = response.data is Map ? response.data['data'] : null;
      final raw = data is Map ? data['vault'] : null;
      if (raw is! Map) {
        throw const VaultsException('Resposta inválida do servidor');
      }
      return Vault.fromJson(Map<String, dynamic>.from(raw));
    } on DioException catch (e) {
      throw VaultsException(_messageFor(e));
    }
  }

  Future<void> deleteVault(String vaultId) async {
    try {
      await _dioClient.dio.delete('${ApiEndpoints.vaults}/$vaultId');
    } on DioException catch (e) {
      throw VaultsException(_messageFor(e));
    }
  }

  Future<Vault> addEntry({
    required String vaultId,
    required double amount,
    String entryType = 'deposit',
    String? note,
    DateTime? date,
  }) async {
    try {
      final response = await _dioClient.dio.post(
        '${ApiEndpoints.vaults}/$vaultId/entries',
        data: {
          'amount': amount,
          'entryType': entryType,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          if (date != null) 'date': date.toUtc().toIso8601String(),
        },
      );
      final data = response.data is Map ? response.data['data'] : null;
      final raw = data is Map ? data['vault'] : null;
      if (raw is! Map) {
        throw const VaultsException('Resposta inválida do servidor');
      }
      return Vault.fromJson(Map<String, dynamic>.from(raw));
    } on DioException catch (e) {
      throw VaultsException(_messageFor(e));
    }
  }

  Future<Vault> deleteEntry({
    required String vaultId,
    required String entryId,
  }) async {
    try {
      final response = await _dioClient.dio.delete(
        '${ApiEndpoints.vaults}/$vaultId/entries/$entryId',
      );
      final data = response.data is Map ? response.data['data'] : null;
      final raw = data is Map ? data['vault'] : null;
      if (raw is! Map) {
        throw const VaultsException('Resposta inválida do servidor');
      }
      return Vault.fromJson(Map<String, dynamic>.from(raw));
    } on DioException catch (e) {
      throw VaultsException(_messageFor(e));
    }
  }

  Future<void> _saveCache(List<Vault> vaults) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheListKey,
        jsonEncode([for (final v in vaults) v.toJson()]),
      );
    } catch (_) {}
  }

  Future<List<Vault>?> _readCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheListKey);
      if (raw == null || raw.isEmpty) return null;
      final list = jsonDecode(raw) as List;
      return [
        for (final item in list)
          if (item is Map) Vault.fromJson(Map<String, dynamic>.from(item)),
      ];
    } catch (_) {
      return null;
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
        return 'Tempo de conexão esgotado. Tente novamente.';
      case DioExceptionType.connectionError:
        return 'Sem conexão com o servidor.';
      default:
        return e.message ?? 'Erro inesperado';
    }
  }
}

class VaultsException implements Exception {
  const VaultsException(this.message);
  final String message;
  @override
  String toString() => message;
}
