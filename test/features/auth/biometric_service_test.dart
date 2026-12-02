import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/error_codes.dart' as auth_error;
import 'package:local_auth/local_auth.dart';
import 'package:mocktail/mocktail.dart';

import 'package:kuanto_app/features/auth/services/biometric_service.dart';

class _MockLocalAuthentication extends Mock implements LocalAuthentication {}

void main() {
  late _MockLocalAuthentication auth;
  late BiometricService service;

  setUpAll(() {
    registerFallbackValue(const AuthenticationOptions());
  });

  setUp(() {
    auth = _MockLocalAuthentication();
    service = BiometricService(auth: auth);
  });

  group('BiometricService.isAvailable', () {
    test('retorna true quando o dispositivo é suportado', () async {
      when(() => auth.isDeviceSupported()).thenAnswer((_) async => true);
      when(() => auth.canCheckBiometrics).thenAnswer((_) async => false);

      expect(await service.isAvailable(), isTrue);
    });

    test('retorna false quando não há suporte nem biometria', () async {
      when(() => auth.isDeviceSupported()).thenAnswer((_) async => false);
      when(() => auth.canCheckBiometrics).thenAnswer((_) async => false);

      expect(await service.isAvailable(), isFalse);
    });

    test('retorna false quando ocorre PlatformException', () async {
      when(() => auth.isDeviceSupported())
          .thenThrow(PlatformException(code: auth_error.notAvailable));

      expect(await service.isAvailable(), isFalse);
    });
  });

  group('BiometricService.authenticate', () {
    test('retorna sucesso quando a autenticação é aprovada', () async {
      when(
        () => auth.authenticate(
          localizedReason: any(named: 'localizedReason'),
          options: any(named: 'options'),
        ),
      ).thenAnswer((_) async => true);

      final result = await service.authenticate();

      expect(result.success, isTrue);
      expect(result.isCancelled, isFalse);
      expect(result.errorMessage, isNull);
    });

    test('marca cancelamento quando a autenticação retorna false', () async {
      when(
        () => auth.authenticate(
          localizedReason: any(named: 'localizedReason'),
          options: any(named: 'options'),
        ),
      ).thenAnswer((_) async => false);

      final result = await service.authenticate();

      expect(result.success, isFalse);
      expect(result.isCancelled, isTrue);
      expect(result.errorMessage, isNull);
    });

    test('mapeia PlatformException notEnrolled', () async {
      when(
        () => auth.authenticate(
          localizedReason: any(named: 'localizedReason'),
          options: any(named: 'options'),
        ),
      ).thenThrow(PlatformException(code: auth_error.notEnrolled));

      final result = await service.authenticate();

      expect(result.success, isFalse);
      expect(result.errorMessage, contains('Nenhuma biometria'));
    });

    test('mapeia PlatformException lockedOut', () async {
      when(
        () => auth.authenticate(
          localizedReason: any(named: 'localizedReason'),
          options: any(named: 'options'),
        ),
      ).thenThrow(PlatformException(code: auth_error.lockedOut));

      final result = await service.authenticate();

      expect(result.success, isFalse);
      expect(result.errorMessage, contains('Muitas tentativas'));
    });

    test('mapeia PlatformException notAvailable', () async {
      when(
        () => auth.authenticate(
          localizedReason: any(named: 'localizedReason'),
          options: any(named: 'options'),
        ),
      ).thenThrow(PlatformException(code: auth_error.notAvailable));

      final result = await service.authenticate();

      expect(result.success, isFalse);
      expect(result.errorMessage, contains('não disponível'));
    });
  });
}
