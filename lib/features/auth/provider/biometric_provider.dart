import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/api/endpoints.dart';
import '../../../core/storage/secure_storage_config.dart';
import '../services/biometric_service.dart';

/// Estado do bloqueio biométrico do aplicativo.
class BiometricLockState extends Equatable {
  /// Cria o estado do bloqueio biométrico.
  const BiometricLockState({
    this.isLoading = true,
    this.isEnabled = false,
    this.isAvailable = false,
    this.isLocked = false,
    this.isAuthenticating = false,
    this.errorMessage,
  });

  /// Indica se o estado inicial ainda está a ser carregado.
  final bool isLoading;

  /// Indica se o bloqueio biométrico está ativo.
  final bool isEnabled;

  /// Indica se a biometria está disponível no dispositivo.
  final bool isAvailable;

  /// Indica se o app está atualmente bloqueado.
  final bool isLocked;

  /// Indica se uma autenticação está em andamento.
  final bool isAuthenticating;

  /// Mensagem de erro, quando houver.
  final String? errorMessage;

  /// Cria uma cópia do estado com os valores informados.
  BiometricLockState copyWith({
    bool? isLoading,
    bool? isEnabled,
    bool? isAvailable,
    bool? isLocked,
    bool? isAuthenticating,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BiometricLockState(
      isLoading: isLoading ?? this.isLoading,
      isEnabled: isEnabled ?? this.isEnabled,
      isAvailable: isAvailable ?? this.isAvailable,
      isLocked: isLocked ?? this.isLocked,
      isAuthenticating: isAuthenticating ?? this.isAuthenticating,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        isLoading,
        isEnabled,
        isAvailable,
        isLocked,
        isAuthenticating,
        errorMessage,
      ];
}

/// Gere o estado e a persistência do bloqueio biométrico.
class BiometricLockNotifier extends StateNotifier<BiometricLockState> {
  /// Cria o notifier, inicializando automaticamente quando [autoInit] é true.
  BiometricLockNotifier({
    required BiometricService service,
    required FlutterSecureStorage storage,
    bool autoInit = true,
  })  : _service = service,
        _storage = storage,
        super(const BiometricLockState()) {
    if (autoInit) {
      unawaited(initialize());
    }
  }

  final BiometricService _service;
  final FlutterSecureStorage _storage;

  /// Carrega a configuração persistida e o estado de disponibilidade.
  Future<void> initialize() async {
    try {
      final enabledValue =
          await _storage.read(key: StorageKeys.biometricEnabled);
      final enabled = enabledValue == 'true';
      final available = await _service.isAvailable();

      if (enabled && available) {
        state = state.copyWith(
          isLoading: false,
          isEnabled: true,
          isAvailable: true,
          isLocked: true,
          isAuthenticating: false,
        );
      } else if (enabled && !available) {
        state = state.copyWith(
          isLoading: false,
          isEnabled: false,
          isAvailable: false,
          isLocked: false,
          isAuthenticating: false,
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          isEnabled: false,
          isAvailable: available,
          isLocked: false,
          isAuthenticating: false,
        );
      }
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        isLocked: false,
        isAuthenticating: false,
      );
    }
  }

  /// Ativa ou desativa o bloqueio biométrico.
  // ignore: avoid_positional_boolean_parameters
  Future<bool> setEnabled(bool enabled) async {
    if (enabled) {
      final available = await _service.isAvailable();
      if (!available) {
        state = state.copyWith(
          isAvailable: false,
          errorMessage:
              'Biometria ou bloqueio de tela não disponível neste dispositivo.',
        );
        return false;
      }

      state = state.copyWith(
        isAuthenticating: true,
        clearError: true,
      );

      final result = await _service.authenticate(
        localizedReason:
            'Confirme sua identidade para ativar o bloqueio do app',
      );

      if (result.success) {
        await _storage.write(
          key: StorageKeys.biometricEnabled,
          value: 'true',
        );
        state = state.copyWith(
          isEnabled: true,
          isAvailable: true,
          isLocked: false,
          isAuthenticating: false,
          clearError: true,
        );
        return true;
      }

      state = state.copyWith(
        isAuthenticating: false,
        errorMessage: result.errorMessage,
      );
      return false;
    }

    await _storage.delete(key: StorageKeys.biometricEnabled);
    state = state.copyWith(
      isEnabled: false,
      isLocked: false,
      clearError: true,
    );
    return true;
  }

  /// Bloqueia o app, se o bloqueio biométrico estiver ativo.
  void lock() {
    if (state.isEnabled && !state.isAuthenticating && !state.isLocked) {
      state = state.copyWith(isLocked: true, clearError: true);
    }
  }

  /// Remove o bloqueio sem solicitar autenticação.
  void resetLock() {
    state = state.copyWith(isLocked: false, clearError: true);
  }

  /// Solicita a biometria para desbloquear o app.
  Future<bool> unlock() async {
    if (!state.isEnabled || !state.isLocked) {
      return true;
    }

    if (state.isAuthenticating) {
      return false;
    }

    state = state.copyWith(
      isAuthenticating: true,
      clearError: true,
    );

    final result = await _service.authenticate(
      localizedReason: 'Desbloqueie o Kuanto para continuar',
    );

    if (result.success) {
      state = state.copyWith(
        isLocked: false,
        isAuthenticating: false,
        clearError: true,
      );
      return true;
    }

    state = state.copyWith(
      isLocked: true,
      isAuthenticating: false,
      errorMessage: result.errorMessage,
    );
    return false;
  }
}

/// Fornece o [BiometricService].
final biometricServiceProvider = Provider<BiometricService>(
  (ref) => BiometricService(),
);

/// Fornece o armazenamento seguro configurado.
final biometricStorageProvider = Provider<FlutterSecureStorage>(
  (ref) => SecureStorageConfig.create(),
);

/// Fornece o notifier do bloqueio biométrico.
final biometricLockProvider =
    StateNotifierProvider<BiometricLockNotifier, BiometricLockState>(
  (ref) => BiometricLockNotifier(
    service: ref.watch(biometricServiceProvider),
    storage: ref.watch(biometricStorageProvider),
  ),
);
