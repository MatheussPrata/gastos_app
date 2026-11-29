import 'package:flutter/services.dart';
import 'package:local_auth/error_codes.dart' as auth_error;
import 'package:local_auth/local_auth.dart';

/// Resultado de uma tentativa de autenticação biométrica.
class BiometricAuthResult {
  /// Cria um resultado de autenticação.
  const BiometricAuthResult({
    required this.success,
    this.errorMessage,
    this.isCancelled = false,
  });

  /// Indica se a autenticação foi concluída com sucesso.
  final bool success;

  /// Mensagem de erro legível, quando houver.
  final String? errorMessage;

  /// Indica se a autenticação foi cancelada pelo utilizador.
  final bool isCancelled;
}

/// Serviço responsável por interagir com a autenticação local do dispositivo.
class BiometricService {
  /// Cria o serviço, com uma instância opcional de [LocalAuthentication].
  BiometricService({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  /// Indica se o dispositivo suporta biometria ou bloqueio de tela.
  Future<bool> isAvailable() async {
    try {
      final isDeviceSupported = await _auth.isDeviceSupported();
      final canCheckBiometrics = await _auth.canCheckBiometrics;
      return isDeviceSupported || canCheckBiometrics;
    } on PlatformException {
      return false;
    }
  }

  /// Retorna os tipos de biometria disponíveis no dispositivo.
  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      return await _auth.getAvailableBiometrics();
    } on PlatformException {
      return const <BiometricType>[];
    }
  }

  /// Solicita a autenticação do utilizador.
  Future<BiometricAuthResult> authenticate({
    String localizedReason = 'Autentique-se para acessar o Kuanto',
  }) async {
    try {
      final success = await _auth.authenticate(
        localizedReason: localizedReason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false, // ignore: avoid_redundant_argument_values
        ),
      );

      if (success) {
        return const BiometricAuthResult(success: true);
      }

      return const BiometricAuthResult(success: false, isCancelled: true);
    } on PlatformException catch (e) {
      return BiometricAuthResult(
        success: false,
        errorMessage: _mapError(e.code),
      );
    }
  }

  String _mapError(String code) {
    switch (code) {
      case auth_error.notAvailable:
        return 'Biometria não disponível neste dispositivo.';
      case auth_error.notEnrolled:
        return 'Nenhuma biometria cadastrada. Configure uma nas configurações do dispositivo.';
      case auth_error.passcodeNotSet:
        return 'Nenhum bloqueio de tela configurado. Defina um PIN ou padrão nas configurações do dispositivo.';
      case auth_error.lockedOut:
        return 'Muitas tentativas. Aguarde alguns instantes e tente novamente.';
      case auth_error.permanentlyLockedOut:
        return 'Autenticação bloqueada permanentemente. Desbloqueie o dispositivo para continuar.';
      default:
        return 'Não foi possível autenticar. Tente novamente.';
    }
  }
}
