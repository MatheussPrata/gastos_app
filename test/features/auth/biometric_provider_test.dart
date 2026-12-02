import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:kuanto_app/core/api/endpoints.dart';
import 'package:kuanto_app/features/auth/provider/biometric_provider.dart';
import 'package:kuanto_app/features/auth/services/biometric_service.dart';

class _MockBiometricService extends Mock implements BiometricService {}

class _MockFlutterSecureStorage extends Mock
    implements FlutterSecureStorage {}

class _TestableNotifier extends BiometricLockNotifier {
  _TestableNotifier({
    required BiometricService service,
    required FlutterSecureStorage storage,
  }) : super(service: service, storage: storage, autoInit: false);

  void seed(BiometricLockState newState) {
    state = newState;
  }
}

void main() {
  late _MockBiometricService service;
  late _MockFlutterSecureStorage storage;
  late BiometricLockNotifier notifier;

  setUp(() {
    service = _MockBiometricService();
    storage = _MockFlutterSecureStorage();
    notifier = BiometricLockNotifier(
      service: service,
      storage: storage,
      autoInit: false,
    );
  });

  group('BiometricLockNotifier.initialize', () {
    test('storage true e dispositivo disponível bloqueia o app', () async {
      when(() => storage.read(key: StorageKeys.biometricEnabled))
          .thenAnswer((_) async => 'true');
      when(() => service.isAvailable()).thenAnswer((_) async => true);

      await notifier.initialize();

      expect(notifier.state.isEnabled, isTrue);
      expect(notifier.state.isLocked, isTrue);
      expect(notifier.state.isAvailable, isTrue);
      expect(notifier.state.isLoading, isFalse);
    });

    test('storage true mas dispositivo indisponível desativa o bloqueio',
        () async {
      when(() => storage.read(key: StorageKeys.biometricEnabled))
          .thenAnswer((_) async => 'true');
      when(() => service.isAvailable()).thenAnswer((_) async => false);

      await notifier.initialize();

      expect(notifier.state.isEnabled, isFalse);
      expect(notifier.state.isLocked, isFalse);
      expect(notifier.state.isAvailable, isFalse);
      expect(notifier.state.isLoading, isFalse);
    });

    test('storage nulo mantém bloqueio desativado mas disponível', () async {
      when(() => storage.read(key: StorageKeys.biometricEnabled))
          .thenAnswer((_) async => null);
      when(() => service.isAvailable()).thenAnswer((_) async => true);

      await notifier.initialize();

      expect(notifier.state.isEnabled, isFalse);
      expect(notifier.state.isLocked, isFalse);
      expect(notifier.state.isAvailable, isTrue);
      expect(notifier.state.isLoading, isFalse);
    });
  });

  group('BiometricLockNotifier.setEnabled', () {
    test('ativa e persiste quando a autenticação tem sucesso', () async {
      when(() => service.isAvailable()).thenAnswer((_) async => true);
      when(
        () => service.authenticate(
          localizedReason: any(named: 'localizedReason'),
        ),
      ).thenAnswer((_) async => const BiometricAuthResult(success: true));
      when(
        () => storage.write(
          key: any(named: 'key'),
          value: any(named: 'value'),
        ),
      ).thenAnswer((_) async {});

      final result = await notifier.setEnabled(true);

      expect(result, isTrue);
      verify(
        () => storage.write(
          key: StorageKeys.biometricEnabled,
          value: 'true',
        ),
      ).called(1);
      expect(notifier.state.isEnabled, isTrue);
      expect(notifier.state.isLocked, isFalse);
    });

    test('não persiste quando a autenticação falha ou é cancelada', () async {
      when(() => service.isAvailable()).thenAnswer((_) async => true);
      when(
        () => service.authenticate(
          localizedReason: any(named: 'localizedReason'),
        ),
      ).thenAnswer(
        (_) async => const BiometricAuthResult(
          success: false,
          errorMessage: 'Falha na autenticação',
        ),
      );

      final result = await notifier.setEnabled(true);

      expect(result, isFalse);
      verifyNever(
        () => storage.write(
          key: any(named: 'key'),
          value: any(named: 'value'),
        ),
      );
      expect(notifier.state.isEnabled, isFalse);
      expect(notifier.state.errorMessage, 'Falha na autenticação');
    });

    test('retorna false e propaga erro quando dispositivo indisponível',
        () async {
      when(() => service.isAvailable()).thenAnswer((_) async => false);

      final result = await notifier.setEnabled(true);

      expect(result, isFalse);
      expect(notifier.state.isAvailable, isFalse);
      expect(notifier.state.errorMessage, isNotNull);
      verifyNever(
        () => service.authenticate(
          localizedReason: any(named: 'localizedReason'),
        ),
      );
    });

    test('desativa, remove do storage e desbloqueia', () async {
      when(() => storage.read(key: StorageKeys.biometricEnabled))
          .thenAnswer((_) async => 'true');
      when(() => service.isAvailable()).thenAnswer((_) async => true);
      await notifier.initialize();
      when(
        () => storage.delete(key: any(named: 'key')),
      ).thenAnswer((_) async {});

      final result = await notifier.setEnabled(false);

      expect(result, isTrue);
      verify(
        () => storage.delete(key: StorageKeys.biometricEnabled),
      ).called(1);
      expect(notifier.state.isEnabled, isFalse);
      expect(notifier.state.isLocked, isFalse);
    });
  });

  group('BiometricLockNotifier.lock', () {
    test('bloqueia quando o recurso está ativo', () async {
      when(() => storage.read(key: StorageKeys.biometricEnabled))
          .thenAnswer((_) async => 'true');
      when(() => service.isAvailable()).thenAnswer((_) async => true);
      await notifier.initialize();
      notifier.resetLock();

      notifier.lock();

      expect(notifier.state.isLocked, isTrue);
    });

    test('mantém desbloqueado quando o recurso está inativo', () async {
      when(() => storage.read(key: StorageKeys.biometricEnabled))
          .thenAnswer((_) async => null);
      when(() => service.isAvailable()).thenAnswer((_) async => true);
      await notifier.initialize();

      notifier.lock();

      expect(notifier.state.isLocked, isFalse);
    });

    test('ignora enquanto uma autenticação está em andamento', () {
      final testable = _TestableNotifier(service: service, storage: storage);
      testable.seed(
        const BiometricLockState(
          isLoading: false,
          isEnabled: true,
          isAvailable: true,
          isAuthenticating: true,
        ),
      );

      testable.lock();

      expect(testable.state.isLocked, isFalse);
      expect(testable.state.isAuthenticating, isTrue);
    });
  });

  group('BiometricLockNotifier.unlock', () {
    test('desbloqueia e limpa erro quando autenticação tem sucesso', () async {
      when(() => storage.read(key: StorageKeys.biometricEnabled))
          .thenAnswer((_) async => 'true');
      when(() => service.isAvailable()).thenAnswer((_) async => true);
      await notifier.initialize();
      when(
        () => service.authenticate(
          localizedReason: any(named: 'localizedReason'),
        ),
      ).thenAnswer((_) async => const BiometricAuthResult(success: true));

      final result = await notifier.unlock();

      expect(result, isTrue);
      expect(notifier.state.isLocked, isFalse);
      expect(notifier.state.errorMessage, isNull);
    });

    test('permanece bloqueado com erro quando autenticação falha', () async {
      when(() => storage.read(key: StorageKeys.biometricEnabled))
          .thenAnswer((_) async => 'true');
      when(() => service.isAvailable()).thenAnswer((_) async => true);
      await notifier.initialize();
      when(
        () => service.authenticate(
          localizedReason: any(named: 'localizedReason'),
        ),
      ).thenAnswer(
        (_) async => const BiometricAuthResult(
          success: false,
          errorMessage: 'Biometria não reconhecida',
        ),
      );

      final result = await notifier.unlock();

      expect(result, isFalse);
      expect(notifier.state.isLocked, isTrue);
      expect(notifier.state.errorMessage, 'Biometria não reconhecida');
    });
  });

  group('BiometricLockNotifier.resetLock', () {
    test('remove o bloqueio sem autenticar', () async {
      when(() => storage.read(key: StorageKeys.biometricEnabled))
          .thenAnswer((_) async => 'true');
      when(() => service.isAvailable()).thenAnswer((_) async => true);
      await notifier.initialize();
      expect(notifier.state.isLocked, isTrue);

      notifier.resetLock();

      expect(notifier.state.isLocked, isFalse);
    });
  });
}
