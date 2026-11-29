import 'dart:async';

import 'package:flutter/services.dart';

/// Evento base emitido pelo reconhecimento de voz nativo.
sealed class VoiceInputEvent {
  const VoiceInputEvent();
}

/// O serviço de voz está pronto para ouvir.
class VoiceReadyEvent extends VoiceInputEvent {
  /// Cria um evento de prontidão.
  const VoiceReadyEvent();
}

/// O usuário começou a falar.
class VoiceStartedEvent extends VoiceInputEvent {
  /// Cria um evento de início de fala.
  const VoiceStartedEvent();
}

/// Atualização de volume do microfone.
class VoiceVolumeEvent extends VoiceInputEvent {
  /// Cria um evento de volume.
  const VoiceVolumeEvent(this.volume);

  /// Volume atual em dB.
  final double volume;
}

/// Resultado parcial do reconhecimento.
class VoicePartialEvent extends VoiceInputEvent {
  /// Cria um evento parcial.
  const VoicePartialEvent(this.text);

  /// Texto reconhecido parcialmente.
  final String text;
}

/// Resultados finais do reconhecimento.
class VoiceResultEvent extends VoiceInputEvent {
  /// Cria um evento de resultado.
  const VoiceResultEvent(this.alternatives);

  /// Lista de alternativas reconhecidas.
  final List<String> alternatives;
}

/// O usuário parou de falar.
class VoiceEndedEvent extends VoiceInputEvent {
  /// Cria um evento de fim de fala.
  const VoiceEndedEvent();
}

/// Ocorreu um erro no reconhecimento.
class VoiceErrorEvent extends VoiceInputEvent {
  /// Cria um evento de erro.
  const VoiceErrorEvent(this.error);

  /// Código/nome do erro.
  final String error;
}

/// Resultado da solicitação de permissão de microfone.
class VoicePermissionEvent extends VoiceInputEvent {
  /// Cria um evento de permissão.
  const VoicePermissionEvent({required this.granted});

  /// `true` se a permissão foi concedida.
  final bool granted;
}

/// Encapsula o MethodChannel/EventChannel que conversa com o
/// [SpeechRecognizerHandler] do Android.
///
/// Fora do Android ou em ambiente de teste os métodos retornam valores
/// seguros sem quebrar a UI.
class VoiceInputService {
  /// Cria o serviço com canais opcionais para testes.
  VoiceInputService({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    bool? forceAvailable,
  })  : _methodChannel = methodChannel ??
            const MethodChannel('com.kuanto.gastos/speech'),
        _eventChannel = eventChannel ??
            const EventChannel('com.kuanto.gastos/speech/events'),
        _forceAvailable = forceAvailable;

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final bool? _forceAvailable;

  Stream<VoiceInputEvent>? _events;

  /// Retorna true quando o reconhecimento de voz está disponível.
  Future<bool> isAvailable() async {
    if (_forceAvailable != null) return _forceAvailable;
    try {
      final result = await _methodChannel.invokeMethod<bool>('isAvailable');
      return result ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Inicia o reconhecimento de voz.
  ///
  /// Retorna um mapa indicando se o reconhecimento iniciou e se está
  /// aguardando permissão do usuário.
  Future<Map<String, dynamic>> startListening() async {
    try {
      final result = await _methodChannel.invokeMethod<Map<Object?, Object?>>(
        'startListening',
      );
      if (result == null) {
        return {'started': false, 'waitingPermission': false};
      }
      return {
        'started': result['started'] as bool? ?? false,
        'waitingPermission': result['waitingPermission'] as bool? ?? false,
      };
    } on MissingPluginException {
      return {'started': false, 'waitingPermission': false};
    }
  }

  /// Para o reconhecimento e força o envio do resultado final.
  Future<void> stopListening() async {
    try {
      await _methodChannel.invokeMethod<void>('stopListening');
    } on MissingPluginException {
      // ignore: nada a fazer fora do Android.
    }
  }

  /// Cancela o reconhecimento sem enviar resultado.
  Future<void> cancel() async {
    try {
      await _methodChannel.invokeMethod<void>('cancel');
    } on MissingPluginException {
      // ignore: nada a fazer fora do Android.
    }
  }

  /// Stream contínua de eventos de voz.
  Stream<VoiceInputEvent> get events =>
      _events ??= _eventChannel.receiveBroadcastStream().map(_mapEvent);

  VoiceInputEvent _mapEvent(dynamic raw) {
    final data = raw as Map<Object?, Object?>?;
    final event = data?['event'] as String?;
    final value = data?['value'];
    switch (event) {
      case 'onReadyForSpeech':
        return const VoiceReadyEvent();
      case 'onBeginningOfSpeech':
        return const VoiceStartedEvent();
      case 'onRmsChanged':
        return VoiceVolumeEvent((value as num?)?.toDouble() ?? 0);
      case 'onPartialResults':
        return VoicePartialEvent((value as String?) ?? '');
      case 'onResults':
        final list = (value as List<Object?>?)
                ?.whereType<String>()
                .toList() ??
            const <String>[];
        return VoiceResultEvent(list);
      case 'onEndOfSpeech':
        return const VoiceEndedEvent();
      case 'onError':
        return VoiceErrorEvent((value as String?) ?? 'unknown');
      case 'onPermissionResult':
        return VoicePermissionEvent(granted: value as bool? ?? false);
      default:
        return const VoiceReadyEvent();
    }
  }
}
