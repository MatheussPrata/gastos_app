import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:gastos_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:gastos_app/features/capture_notifications/repository/captured_transactions_repository.dart';
import 'package:gastos_app/features/capture_notifications/services/bank_notification_parser.dart';

/// Serviço que comunica com a camada nativa Android para captura de
/// notificações bancárias. Em plataformas não-Android ou quando os canais
/// falham, opera com fallback gracioso (retorna valores padrão).
class BankNotificationChannelService {
  BankNotificationChannelService({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  })  : _methodChannel = methodChannel ?? _defaultMethodChannel,
        _eventChannel = eventChannel ?? _defaultEventChannel;

  static const MethodChannel _defaultMethodChannel = MethodChannel(
    'com.kuanto.gastos/bank_notifications',
  );
  static const EventChannel _defaultEventChannel = EventChannel(
    'com.kuanto.gastos/bank_notifications_events',
  );

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  Stream<ParsedBankNotification>? _eventStream;

  /// True quando estamos rodando em Android.
  bool get _isAndroid => Platform.isAndroid;

  Future<T> _invoke<T>(String method, [Map<String, dynamic>? arguments]) async {
    if (!_isAndroid) return _fallback<T>(method);
    try {
      final result = await _methodChannel.invokeMethod(
            method,
            arguments,
          ) as T?;
      return result ?? _fallback<T>(method);
    } on MissingPluginException catch (_) {
      return _fallback<T>(method);
    } on PlatformException catch (_) {
      return _fallback<T>(method);
    }
  }

  T _fallback<T>(String method) {
    switch (method) {
      case 'isNotificationAccessEnabled':
      case 'isCaptureEnabled':
        return false as T;
      case 'setCaptureEnabled':
      case 'openNotificationAccessSettings':
        return true as T;
      case 'drainPendingNotifications':
        return <Map<String, dynamic>>[] as T;
      default:
        return null as T;
    }
  }

  /// Verifica se o usuário já concedeu acesso ao listener de notificações.
  Future<bool> isNotificationAccessEnabled() async {
    return _invoke<bool>('isNotificationAccessEnabled');
  }

  /// Abre a tela de configurações de acesso às notificações.
  Future<bool> openNotificationAccessSettings() async {
    return _invoke<bool>('openNotificationAccessSettings');
  }

  /// Verifica se a captura automática está habilitada (opt-in).
  Future<bool> isCaptureEnabled() async {
    return _invoke<bool>('isCaptureEnabled');
  }

  /// Habilita/desabilita a captura automática.
  Future<bool> setCaptureEnabled(bool enabled) async {
    return _invoke<bool>('setCaptureEnabled', {'enabled': enabled});
  }

  /// Drena a fila nativa de notificações capturadas enquanto o app estava fechado.
  Future<List<ParsedBankNotification>> drainPendingNotifications() async {
    final raw = await _invoke<List<dynamic>>('drainPendingNotifications');
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map(ParsedBankNotification.fromMap)
        .toList();
  }

  /// Stream de notificações capturadas em tempo real quando o app está aberto.
  Stream<ParsedBankNotification> get notificationStream {
    if (_eventStream != null) return _eventStream!;
    if (!_isAndroid) {
      _eventStream = const Stream<ParsedBankNotification>.empty();
      return _eventStream!;
    }
    _eventStream = _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .cast<Map<dynamic, dynamic>>()
        .map(ParsedBankNotification.fromMap)
        .handleError((_) => const Stream<ParsedBankNotification>.empty());
    return _eventStream!;
  }

  /// Drena a fila nativa, faz parse e insere rascunhos válidos no Drift.
  Future<int> syncFromNative(
    CapturedTransactionsRepository repository,
    BankNotificationParser parser,
  ) async {
    final notifications = await drainPendingNotifications();
    var inserted = 0;
    for (final notification in notifications) {
      final parsed = parser.parse(notification);
      if (parsed == null) continue;
      final saved = await repository.insertIfNew(parsed);
      if (saved != null) inserted++;
    }
    return inserted;
  }
}
