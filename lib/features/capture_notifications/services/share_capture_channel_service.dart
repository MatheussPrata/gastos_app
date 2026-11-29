import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Payload de um conteúdo compartilhado recebido pelo Android (ACTION_SEND).
class SharedContentPayload {
  const SharedContentPayload({
    this.subject,
    this.text,
    this.mimeType,
    this.fileName,
    this.filePath,
  });

  final String? subject;
  final String? text;
  final String? mimeType;
  final String? fileName;
  final String? filePath;

  factory SharedContentPayload.fromMap(Map<dynamic, dynamic> map) {
    return SharedContentPayload(
      subject: map['subject'] as String?,
      text: map['text'] as String?,
      mimeType: map['mimeType'] as String?,
      fileName: map['fileName'] as String?,
      filePath: map['filePath'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'subject': subject,
      'text': text,
      'mimeType': mimeType,
      'fileName': fileName,
      'filePath': filePath,
    };
  }

  /// Retorna o texto útil para parser: usa [text] ou [subject] como fallback.
  String get bestText => (text?.trim().isNotEmpty == true ? text! : subject ?? '').trim();

  /// True quando o compartilhamento veio com arquivo (imagem/PDF).
  bool get hasFile =>
      fileName?.isNotEmpty == true ||
      (mimeType?.startsWith('image/') == true) ||
      (mimeType == 'application/pdf');
}

/// Serviço que comunica com a camada nativa Android para recebimento de
/// comprovantes compartilhados via ACTION_SEND.
///
/// Em plataformas não-Android ou quando o canal nativo não está disponível,
/// opera com fallback gracioso (streams vazios / payloads nulos).
class ShareCaptureChannelService {
  ShareCaptureChannelService({MethodChannel? methodChannel})
      : _methodChannel = methodChannel ?? _defaultMethodChannel {
    _listenNativeCalls();
  }

  static const MethodChannel _defaultMethodChannel = MethodChannel(
    'com.kuanto.gastos/share_intent',
  );

  final MethodChannel _methodChannel;
  final StreamController<SharedContentPayload> _eventController =
      StreamController<SharedContentPayload>.broadcast();
  Stream<SharedContentPayload>? _eventStream;

  /// True quando estamos rodando em Android.
  bool get _isAndroid => Platform.isAndroid;

  void _listenNativeCalls() {
    if (!_isAndroid) return;
    _methodChannel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedContent') {
        final args = call.arguments;
        if (args is Map) {
          _eventController.add(SharedContentPayload.fromMap(args));
        }
      }
      return null;
    });
  }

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
      case 'consumeInitialSharedContent':
        return null as T;
      default:
        return null as T;
    }
  }

  /// Consome o conteúdo compartilhado que chegou enquanto o app estava fechado
  /// (cold start). Retorna e limpa o payload pendente no lado nativo.
  Future<SharedContentPayload?> consumeInitialSharedContent() async {
    final raw = await _invoke<Map<dynamic, dynamic>?>('consumeInitialSharedContent');
    if (raw == null) return null;
    return SharedContentPayload.fromMap(raw);
  }

  /// Stream de conteúdos compartilhados recebidos enquanto o app está aberto.
  Stream<SharedContentPayload> get onSharedContent {
    if (_eventStream != null) return _eventStream!;
    if (!_isAndroid) {
      _eventStream = const Stream<SharedContentPayload>.empty();
      return _eventStream!;
    }
    _eventStream = _eventController.stream;
    return _eventStream!;
  }
}
