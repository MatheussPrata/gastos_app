import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:kuanto_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:kuanto_app/features/capture_notifications/repository/captured_transactions_repository.dart';
import 'package:kuanto_app/features/capture_notifications/services/bank_notification_parser.dart';
import 'package:kuanto_app/features/capture_notifications/services/notification_listener_channel_service.dart';
import 'package:kuanto_app/features/capture_notifications/services/share_capture_channel_service.dart';
import 'package:kuanto_app/features/categories/repository/categories_repository.dart';
import 'package:kuanto_app/features/imports/services/category_suggestion_service.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:kuanto_app/features/transactions/repository/transactions_repository.dart';

export 'package:kuanto_app/features/capture_notifications/repository/captured_transactions_repository.dart'
    show CapturedTransactionsRepository;

// ---------------------------------------------------------------- providers

final shareCaptureChannelServiceProvider =
    Provider<ShareCaptureChannelService>((ref) {
  return ShareCaptureChannelService();
});

final notificationListenerChannelServiceProvider =
    Provider<NotificationListenerChannelService>((ref) {
  return NotificationListenerChannelService();
});

final notificationListenerEnabledProvider = FutureProvider<bool>((ref) async {
  final service = ref.watch(notificationListenerChannelServiceProvider);
  return service.isEnabled();
});

final capturedTransactionsRepositoryProvider =
    Provider<CapturedTransactionsRepository>((ref) {
  return CapturedTransactionsRepository();
});

final bankNotificationParserProvider = Provider<BankNotificationParser>((ref) {
  return const BankNotificationParser();
});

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

/// Consome o conteúdo compartilhado recebido em cold start e, se contiver
/// valor ou arquivo, insere como rascunho.
Future<CapturedTransaction?> consumeInitialSharedContent(WidgetRef ref) async {
  final service = ref.read(shareCaptureChannelServiceProvider);
  final payload = await service.consumeInitialSharedContent();
  if (payload == null) return null;
  return ingestSharedContent(
    ref,
    subject: payload.subject,
    text: payload.bestText,
    fileName: payload.fileName,
    mimeType: payload.mimeType,
  );
}

/// Faz o parse de um comprovante compartilhado (texto, imagem ou PDF) e
/// insere na fila de rascunhos, respeitando deduplicação por fingerprint.
/// Retorna o item criado ou null se nada puder ser extraído.
Future<CapturedTransaction?> ingestSharedContent(
  WidgetRef ref, {
  String? subject,
  String? text,
  String? fileName,
  String? mimeType,
}) async {
  final parser = ref.read(bankNotificationParserProvider);
  final repository = ref.read(capturedTransactionsRepositoryProvider);

  final parsed = parser.parseSharedReceipt(
    subject: subject,
    text: text,
    fileName: fileName,
    mimeType: mimeType,
    capturedAt: DateTime.now(),
  );
  if (parsed == null) return null;

  final saved = await repository.insertIfNew(parsed);
  if (saved != null) {
    ref.invalidate(pendingCapturesProvider);
    ref.invalidate(pendingCapturesCountProvider);
  }
  return saved;
}

/// Faz o parse de uma notificação bancária capturada em segundo plano e
/// persiste em [PendingCapturedTransactions] respeitando deduplicação por fingerprint.
Future<CapturedTransaction?> ingestBankNotification(
  WidgetRef ref,
  ParsedBankNotification notification,
) async {
  final parser = ref.read(bankNotificationParserProvider);
  final repository = ref.read(capturedTransactionsRepositoryProvider);

  final parsed = parser.parse(notification);
  if (parsed == null) return null;

  final saved = await repository.insertIfNew(parsed);
  if (saved != null) {
    ref.invalidate(pendingCapturesProvider);
    ref.invalidate(pendingCapturesCountProvider);
  }
  return saved;
}

/// Consome notificações bancárias enfileiradas no nativo enquanto o app estava fechado.
Future<int> consumePendingBankNotifications(WidgetRef ref) async {
  final service = ref.read(notificationListenerChannelServiceProvider);
  final pending = await service.consumePendingNotifications();
  var count = 0;
  for (final notification in pending) {
    final saved = await ingestBankNotification(ref, notification);
    if (saved != null) count++;
  }
  return count;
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
