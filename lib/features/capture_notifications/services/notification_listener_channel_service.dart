import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:gastos_app/features/capture_notifications/models/captured_transaction_model.dart';

/// Serviço que comunica com o `KuantoNotificationListenerService` nativo
/// no Android via `MethodChannel` (`com.kuanto.gastos/notifications_listener`).
///
/// Em plataformas não-Android ou quando o plugin não está disponível, opera
/// com fallback gracioso (desativado / streams vazios).
class NotificationListenerChannelService {
  NotificationListenerChannelService({MethodChannel? methodChannel})
      : _methodChannel = methodChannel ?? _defaultMethodChannel {
    _listenNativeCalls();
  }

  static const MethodChannel _defaultMethodChannel = MethodChannel(
    'com.kuanto.gastos/notifications_listener',
  );

  final MethodChannel _methodChannel;
  final StreamController<ParsedBankNotification> _eventController =
      StreamController<ParsedBankNotification>.broadcast();
  Stream<ParsedBankNotification>? _eventStream;

  bool get _isAndroid => Platform.isAndroid;

  void _listenNativeCalls() {
    if (!_isAndroid) return;
    _methodChannel.setMethodCallHandler((call) async {
      if (call.method == 'onNotificationCaptured') {
        final args = call.arguments;
        if (args is Map) {
          _eventController.add(ParsedBankNotification.fromMap(args));
        }
      }
      return null;
    });
  }

  Future<T> _invoke<T>(String method, T fallback) async {
    if (!_isAndroid) return fallback;
    try {
      final result = await _methodChannel.invokeMethod<T>(method);
      return result ?? fallback;
    } on MissingPluginException {
      return fallback;
    } on PlatformException {
      return fallback;
    }
  }

  /// Verifica se o acesso às notificações está habilitado nas configurações do Android.
  Future<bool> isEnabled() => _invoke<bool>('isEnabled', false);

  /// Abre a tela de permissões de acesso a notificações do Android.
  Future<bool> openSettings() => _invoke<bool>('openSettings', false);

  /// Consome notificações bancárias enfileiradas enquanto o app estava fechado.
  Future<List<ParsedBankNotification>> consumePendingNotifications() async {
    if (!_isAndroid) return const [];
    try {
      final raw = await _methodChannel
          .invokeMethod<List<dynamic>>('consumePendingNotifications');
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(ParsedBankNotification.fromMap)
          .toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  /// Stream de notificações bancárias capturadas com o app em execução.
  Stream<ParsedBankNotification> get onNotificationCaptured {
    if (_eventStream != null) return _eventStream!;
    if (!_isAndroid) {
      _eventStream = const Stream<ParsedBankNotification>.empty();
      return _eventStream!;
    }
    _eventStream = _eventController.stream;
    return _eventStream!;
  }
}
