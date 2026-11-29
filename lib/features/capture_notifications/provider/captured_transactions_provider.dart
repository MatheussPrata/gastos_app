import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:gastos_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:gastos_app/features/capture_notifications/repository/captured_transactions_repository.dart';
import 'package:gastos_app/features/capture_notifications/services/bank_notification_channel_service.dart';
import 'package:gastos_app/features/capture_notifications/services/bank_notification_parser.dart';
import 'package:gastos_app/features/categories/repository/categories_repository.dart';
import 'package:gastos_app/features/imports/services/category_suggestion_service.dart';
import 'package:gastos_app/features/transactions/models/transaction_models.dart';
import 'package:gastos_app/features/transactions/provider/transactions_provider.dart';
import 'package:gastos_app/features/transactions/repository/transactions_repository.dart';

export 'package:gastos_app/features/capture_notifications/repository/captured_transactions_repository.dart'
    show CapturedTransactionsRepository;

// ---------------------------------------------------------------- providers

final bankNotificationChannelServiceProvider =
    Provider<BankNotificationChannelService>((ref) {
  return BankNotificationChannelService();
});

final capturedTransactionsRepositoryProvider =
    Provider<CapturedTransactionsRepository>((ref) {
  return CapturedTransactionsRepository();
});

final bankNotificationParserProvider = Provider<BankNotificationParser>((ref) {
  return const BankNotificationParser();
});

/// Estado atual do opt-in de captura bancária.
final bankCaptureEnabledProvider = StateNotifierProvider<
    BankCaptureEnabledNotifier, AsyncValue<bool>>((ref) {
  final service = ref.watch(bankNotificationChannelServiceProvider);
  return BankCaptureEnabledNotifier(service);
});

class BankCaptureEnabledNotifier extends StateNotifier<AsyncValue<bool>> {
  BankCaptureEnabledNotifier(this._service)
      : super(const AsyncValue.loading()) {
    _load();
  }

  final BankNotificationChannelService _service;

  Future<void> _load() async {
    try {
      final enabled = await _service.isCaptureEnabled();
      state = AsyncValue.data(enabled);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> setEnabled(bool enabled) async {
    try {
      state = const AsyncValue.loading();
      await _service.setCaptureEnabled(enabled);
      state = AsyncValue.data(enabled);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}

/// Estado atual da permissão de acesso às notificações.
final bankNotificationAccessProvider = StateNotifierProvider<
    BankNotificationAccessNotifier, AsyncValue<bool>>((ref) {
  final service = ref.watch(bankNotificationChannelServiceProvider);
  return BankNotificationAccessNotifier(service);
});

class BankNotificationAccessNotifier extends StateNotifier<AsyncValue<bool>> {
  BankNotificationAccessNotifier(this._service)
      : super(const AsyncValue.loading()) {
    _load();
  }

  final BankNotificationChannelService _service;

  Future<void> _load() async {
    try {
      final enabled = await _service.isNotificationAccessEnabled();
      state = AsyncValue.data(enabled);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> refresh() => _load();

  Future<bool> openSettings() async {
    try {
      return await _service.openNotificationAccessSettings();
    } catch (_) {
      return false;
    }
  }
}

/// Stream de rascunhos pendentes.
final pendingCapturesProvider = StreamProvider<List<CapturedTransaction>>((ref) {
  final repository = ref.watch(capturedTransactionsRepositoryProvider);
  return repository.watchPending();
});

/// Stream da contagem de rascunhos pendentes.
final pendingCapturesCountProvider = StreamProvider<int>((ref) {
  final repository = ref.watch(capturedTransactionsRepositoryProvider);
  return repository.watchPendingCount();
});

// ---------------------------------------------------------------- actions

/// Sincroniza notificações nativas com o Drift de forma segura.
Future<int> syncPendingBankNotifications(WidgetRef ref) async {
  final service = ref.read(bankNotificationChannelServiceProvider);
  final repository = ref.read(capturedTransactionsRepositoryProvider);
  final parser = ref.read(bankNotificationParserProvider);
  final inserted = await service.syncFromNative(repository, parser);
  if (inserted > 0) {
    ref.invalidate(pendingCapturesProvider);
    ref.invalidate(pendingCapturesCountProvider);
  }
  return inserted;
}

/// Confirma um rascunho em 1 toque, criando uma [Transaction] real.
/// Retorna a transação criada ou null em caso de erro.
Future<Transaction?> confirmCapturedTransaction(
  WidgetRef ref, {
  required CapturedTransaction capture,
  required String userId,
}) async {
  final txRepository = ref.read(transactionsRepositoryProvider);
  final capturedRepository = ref.read(capturedTransactionsRepositoryProvider);
  final categoriesRepo = ref.read(categoriesRepositoryProvider);

  final categories = await categoriesRepo.getCategories();
  final history = await txRepository.getTransactions(limit: 200);

  final suggestedCategoryId = CategorySuggestionService.suggestCategory(
    description: capture.description,
    isExpense: capture.isExpense,
    history: history,
    availableCategories: categories,
  );

  final now = DateTime.now();
  final transaction = Transaction(
    id: const Uuid().v4(),
    userId: userId,
    amount: capture.amount,
    description: capture.description,
    date: capture.transactionDate,
    categoryId: suggestedCategoryId,
    paymentMethod: capture.paymentMethod ?? '',
    isExpense: capture.isExpense,
    createdAt: now,
    updatedAt: now,
  );

  await txRepository.createTransaction(transaction);
  await capturedRepository.markConfirmed(capture.id);

  _invalidateTransactionProviders(ref);
  ref.invalidate(pendingCapturesProvider);
  ref.invalidate(pendingCapturesCountProvider);

  return transaction;
}

/// Descarta um rascunho capturado.
Future<void> discardCapturedTransaction(
  WidgetRef ref, {
  required String captureId,
}) async {
  final repository = ref.read(capturedTransactionsRepositoryProvider);
  await repository.markDiscarded(captureId);
  ref.invalidate(pendingCapturesProvider);
  ref.invalidate(pendingCapturesCountProvider);
}

void _invalidateTransactionProviders(WidgetRef ref) {
  ref.invalidate(monthTransactionsProvider);
  ref.invalidate(transactionsListProvider);
  ref.invalidate(monthlyStatsProvider);
  ref.invalidate(recentMonthlyStatsProvider);
}
